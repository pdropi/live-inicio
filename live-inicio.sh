#!/bin/bash
# uso: bash vai.sh "URL" [segundos_iniciais]
# Tenta, em ordem:
#   1) fragmentos via curl (lives)
#   2) arquivo desse vídeo já baixado na pasta
#   3) mpv + yt-dlp (com cookies e depois sem)
# Coloque o cookies.txt na mesma pasta do script.

DIR_SCRIPT="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
FORMATO="bestvideo[height<=480]+bestaudio/best[height<=480]/worst"
# manter: aumentar LOTE pode baixar mais rápido, mas pode travar em processador fraco.
# em computador antigo estabilizou com 2, que dá 4 urls por vez
LOTE=2
RC=(--remote-components ejs:github)

# yt-dlp: "com" usa cookies, "sem" não usa
yt() {
  local modo="$1"; shift
  if [ "$modo" = com ]; then
    yt-dlp "${RC[@]}" --cookies "$COOKIES" "$@"
  else
    yt-dlp "${RC[@]}" "$@"
  fi
}

# preenche UV e UA; tenta sem e com cookies (live-from-start + cookies costuma falhar)
obter_urls() {
  local modo novas
  for modo in sem com; do
    [ "$modo" = com ] && [ -z "$COOKIES" ] && continue
    mapfile -t novas < <(yt "$modo" --live-from-start --no-warnings -f "135,140" -g "$URL" 2>.erro)
    case "${novas[0]}" in *itag=135*|*itag/135*) ;; *) continue ;; esac
    case "${novas[1]}" in *itag=140*|*itag/140*) ;; *) continue ;; esac
    UV="${novas[0]}"
    UA="${novas[1]}"
    return 0
  done
  return 1
}

# só grava o destino se o fragmento veio inteiro
buscar() {
  if curl -sf --retry 3 --max-time 60 "$1&sq=$2" -o "$3.tmp"; then
    mv "$3.tmp" "$3"
  else
    rm -f "$3.tmp"
    return 1
  fi
}

# roda em segundo plano: anexa os fragmentos em ordem
baixar() {
  local n="$1" k ok falhas=0
  while [ "$falhas" -lt 60 ]; do
    rm -f .p_*
    for k in $(seq 0 $((LOTE - 1))); do
      buscar "$UV" $((n + k)) ".p_v$k" &
      buscar "$UA" $((n + k)) ".p_a$k" &
    done
    wait
    ok=0
    for k in $(seq 0 $((LOTE - 1))); do
      [ -s ".p_v$k" ] && [ -s ".p_a$k" ] || break
      cat ".p_v$k" >> live_v.mp4
      cat ".p_a$k" >> live_a.m4a
      ok=$((ok + 1))
    done
    n=$((n + ok))

    if [ "$ok" -gt 0 ]; then
      falhas=0
    else
      falhas=$((falhas + 1))
    fi
    if [ "$ok" -lt "$LOTE" ]; then
      sleep 2
      # a cada 8 tentativas sem nada, a URL pode ter expirado
      if [ "$falhas" -gt 0 ] && [ $((falhas % 8)) -eq 0 ]; then
        echo "[aviso] sem fragmentos novos; renovando a URL..." >&2
        obter_urls || echo "[aviso] não consegui renovar." >&2
      fi
    fi
  done
  echo "[aviso] a live parece ter terminado." >&2
}

# retorna 0 se tocou; 1 para tentar o próximo método
metodo_curl() (
  echo "== Método 1: fragmentos via curl =="
  if ! obter_urls; then
    echo "Sem URLs 135/140. Último erro:"; tail -n 2 .erro
    exit 1
  fi

  rm -f live_v.mp4 live_a.m4a .p_* .t_v .t_a .hdr .fv .fa
  PID_F=""; PID_TV=""; PID_TA=""
  limpar() {
    [ -n "$PID_F" ] && pkill -P "$PID_F" 2>/dev/null
    kill $PID_F $PID_TV $PID_TA 2>/dev/null
    rm -f .p_* .t_v .t_a .hdr .fv .fa
  }
  trap limpar EXIT
  trap 'exit 130' INT TERM

  # --max-filesize evita baixar um vídeo inteiro caso não seja live
  curl -sf --retry 3 --max-time 60 --max-filesize 20M -D .hdr "$UV&sq=0" -o live_v.mp4 || exit 1
  HSEQ=$(tr -d '\r' < .hdr | awk -F': ' 'tolower($1)=="x-head-seqnum"{v=$2} END{print v}')
  HMS=$(tr -d '\r' < .hdr | awk -F': ' 'tolower($1)=="x-head-time-millis"{v=$2} END{print v}')
  if ! [[ "$HSEQ" =~ ^[1-9][0-9]*$ ]]; then
    echo "Não parece ser uma live fragmentada."
    exit 1
  fi
  buscar "$UA" 0 live_a.m4a || exit 1

  DUR=$(awk -v m="${HMS:-0}" -v s="$HSEQ" 'BEGIN{d=m/s/1000; if (d<=0) d=5; printf "%.3f", d}')
  if [ -n "$START" ]; then
    SEQ0=$(awk -v t="$START" -v d="$DUR" 'BEGIN{printf "%d", t/d}')
  else
    SEQ0=$((HSEQ - 3))   # sem tempo: perto do ao vivo
  fi
  [ "$SEQ0" -lt 1 ] && SEQ0=1
  if [ "$SEQ0" -ge "$HSEQ" ]; then
    echo "[aviso] tempo maior que a live; indo para perto do ao vivo."
    SEQ0=$((HSEQ > 3 ? HSEQ - 3 : 1))
  fi
  echo "Fragmento de ~${DUR}s; começando no $SEQ0 (ao vivo: $HSEQ)"

  # descarta o fragmento 0 se o do ponto pedido tiver o próprio cabeçalho
  if [ "$SEQ0" -gt 1 ]; then
    buscar "$UV" "$SEQ0" .t_v &
    buscar "$UA" "$SEQ0" .t_a &
    wait
    if grep -qa moov .t_v 2>/dev/null && grep -qa moov .t_a 2>/dev/null; then
      : > live_v.mp4; : > live_a.m4a
    fi
  fi

  baixar "$SEQ0" &
  PID_F=$!

  echo "Aguardando os primeiros dados..."
  espera=0
  until [ "$(stat -c %s live_v.mp4)" -gt 200000 ] && [ "$(stat -c %s live_a.m4a)" -gt 30000 ]; do
    sleep 1
    espera=$((espera + 1))
    if [ "$espera" -ge 90 ] || ! kill -0 "$PID_F" 2>/dev/null; then
      echo "Os dados não chegaram."
      exit 1
    fi
  done

  mkfifo .fv .fa
  # --pid: o tail encerra quando o download acaba, e o mpv chega ao fim
  tail -c +1 -f --pid="$PID_F" live_v.mp4 > .fv 2>/dev/null &
  PID_TV=$!
  tail -c +1 -f --pid="$PID_F" live_a.m4a > .fa 2>/dev/null &
  PID_TA=$!

  mpv "${MPV_BASE[@]}" --msg-level=ffmpeg/demuxer=error \
      --loop-file=no --loop-playlist=no --keep-open=no \
      --cache=yes --demuxer-max-bytes=100MiB --demuxer-max-back-bytes=100MiB \
      --audio-file=.fa .fv
  case $? in 0|4) exit 0 ;; *) exit 1 ;; esac
)

metodo_arquivo() {
  echo "== Método 2: arquivo já baixado =="
  [ -n "$ID" ] || return 1
  local arq
  # só aceita arquivos com o ID do vídeo no nome, do mais novo ao mais antigo
  while IFS= read -r arq; do
    echo "Tentando: $arq"
    mpv "${MPV_BASE[@]}" "${MPV_START[@]}" "$arq"
    case $? in 0|4) return 0 ;; esac
  done < <(find "$DIR_SCRIPT" -maxdepth 1 -type f -name "*$ID*" -size +1M \
             ! -name '*.ytdl' -printf '%T@ %p\n' | sort -rn | cut -d' ' -f2-)
  return 1
}

metodo_mpv() {
  local modo opts
  for modo in com sem; do
    [ "$modo" = com ] && [ -z "$COOKIES" ] && continue
    echo "== Método 3: mpv + yt-dlp ($modo cookies) =="
    opts=(--ytdl-raw-options-append=remote-components=ejs:github)
    [ "$modo" = com ] && opts+=(--ytdl-raw-options-append=cookies="$COOKIES")
    mpv "${MPV_BASE[@]}" "${MPV_START[@]}" "${opts[@]}" \
        --script-opts=ytdl_hook-ytdl_path="$(command -v yt-dlp)" \
        --ytdl-format="$FORMATO" "$URL"
    case $? in 0|4) return 0 ;; esac
  done
  return 1
}

live_inicio() (
  URL="$1"
  START="$2"
  if [ -z "$URL" ]; then
    echo "uso: bash vai.sh URL [start_em_segundos]"; exit 1
  fi
  if [ -n "$START" ] && ! [[ "$START" =~ ^[0-9]+$ ]]; then
    echo "O tempo deve ser em segundos (número inteiro)."; exit 1
  fi
  cd "$DIR_SCRIPT" || exit 1

  # trabalha numa cópia, porque o yt-dlp regrava o arquivo de cookies
  COOKIES=""
  if [ -s cookies.txt ]; then
    COOKIES="$DIR_SCRIPT/.cookies_uso.txt"
    if [ ! -s "$COOKIES" ] || [ cookies.txt -nt "$COOKIES" ]; then
      (umask 077; cp cookies.txt "$COOKIES")
    fi
    awk -F'\t' '$6=="LOGIN_INFO"{a=1} END{exit !a}' cookies.txt ||
      echo "[aviso] cookies.txt sem LOGIN_INFO: o login pode não funcionar."
  else
    echo "[aviso] cookies.txt não encontrado; seguindo sem cookies."
  fi

  ID=$(echo "$URL" | sed -nE 's#.*(v=|youtu\.be/|/live/|/shorts/)([A-Za-z0-9_-]{11}).*#\2#p')

  cat > .seekwatch.lua <<'EOF'
local last = nil
mp.observe_property("time-pos", "number", function(_, t)
  if t == nil then return end
  if last and math.abs(t - last) > 3 then
    print(string.format("[SEEK] %s: %.1fs -> %.1fs",
      (t > last) and "avanço" or "retrocesso", last, t))
  end
  last = t
end)
EOF
  MPV_BASE=(--script="$DIR_SCRIPT/.seekwatch.lua")
  MPV_START=()
  [ -n "$START" ] && MPV_START=(--start="$START")

  modo=sem; [ -n "$COOKIES" ] && modo=com
  STATUS=$(yt "$modo" --no-warnings --ignore-no-formats-error --print live_status "$URL" 2>.erro | tail -n 1)
  echo "Status: ${STATUS:-desconhecido}"
  [ -z "$STATUS" ] && tail -n 2 .erro

  metodo_curl && exit 0
  metodo_arquivo && exit 0
  metodo_mpv && exit 0
  echo "Nenhum método funcionou. Para diagnosticar:"
  echo "  yt-dlp -v --cookies \"$DIR_SCRIPT/cookies.txt\" -F \"$URL\""
  exit 1
)

live_inicio "$@"
