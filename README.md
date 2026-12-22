# 🎬 Live Inicio (yt-dlp + curl + mpv)

Permite assistir vídeos do YouTube de forma mais leve que no navegador, contornando limitações nativas do `mpv`.

[Português](#-português) | [English](#-english)

---

## 🇧🇷 Português

O **live-inicio** é um script em Bash para Linux que abre transmissões ao vivo (ou vídeos) no `mpv`, em até 480p. Em lives, começa no ponto escolhido **sem baixar o conteúdo anterior**, o que é útil em computadores antigos, minipcs e no Raspberry Pi.

### ❓ O problema

- O `--start=` do `mpv` não funciona bem em transmissões ao vivo.
- Com `--live-from-start`, o `yt-dlp` baixa os fragmentos desde o início. Em lives longas, isso gasta banda, tempo e disco.

### 💡 A solução

O script lê os cabeçalhos `x-head-seqnum` e `x-head-time-millis`, calcula o número do fragmento (`sq`) correspondente ao tempo pedido, baixa em paralelo com `curl` e entrega os dados ao `mpv` por FIFOs.

Se um método falhar, ele tenta o próximo:

1. **Fragmentos via curl** (lives, formatos 135 e 140).
2. **Arquivo já baixado** na pasta do script, com o ID do vídeo no nome.
3. **mpv + yt-dlp**, com cookies e depois sem.

Fragmentos incompletos são descartados, URLs expiradas são renovadas e o download para quando a live termina.

### 📋 Requisitos

- **Bash**, **curl**, **mpv**, **yt-dlp**
- **Deno** (runtime JavaScript usado pelo `yt-dlp`)
- **Python 3** (só para o `cria_cookie.py`)
- Utilitários padrão do Linux (GNU coreutils, `find`, `awk`, `grep`, `sed`)

```bash
sudo apt update && sudo apt install mpv curl python3 pipx   # Debian, Ubuntu, Raspberry Pi OS
pipx install "yt-dlp[default]"
curl -fsSL https://deno.land/install.sh | sh
```

Confira se `yt-dlp` e `deno` estão no `PATH`.

### 🚀 Instalação e uso

```bash
git clone https://github.com/pdropi/live-inicio.git
cd live-inicio
chmod +x live-inicio.sh

./live-inicio.sh "https://www.youtube.com/watch?v=EXEMPLO"        # live: perto do ao vivo
./live-inicio.sh "https://www.youtube.com/watch?v=EXEMPLO" 7200   # a partir de 2 horas
```

Nos métodos 2 e 3, o tempo é repassado ao `--start` do `mpv` e pode não funcionar em lives.

### 🍪 Cookies (erro "Sign in to confirm you're not a bot")

1. Numa janela anônima, faça login no YouTube e abra `https://www.youtube.com/robots.txt`.
2. Aperte F12, vá em **Armazenamento** (Firefox) ou **Application** (Chrome) e abra **Cookies**.
3. Copie as linhas, cole em `header.txt` na pasta do projeto e feche a janela anônima.
4. Gere o `cookies.txt` e apague o `header.txt`:

```bash
python3 cria_cookie.py      # ou: python3 cria_cookie.py outro_arquivo.txt
rm header.txt
```

O conversor também aceita o cabeçalho `Cookie:` e linhas `"nome": "valor"`. O script usa uma cópia (`.cookies_uso.txt`), porque o `yt-dlp` regrava o arquivo de cookies.

> ⚠️ Os cookies dão acesso à sua conta: **nunca** os publique nem envie ao Git. Prefira uma conta secundária, pois o YouTube pode bloquear contas usadas com o `yt-dlp`.

### ⚙️ Ajustes e limitações

- `LOTE=2` baixa 2 fragmentos de vídeo e 2 de áudio em paralelo. Máquinas mais fortes podem aumentar.
- `FORMATO` define a qualidade no método 3.
- No método curl, saltar para além do que já foi carregado pode corromper a reprodução.
- Mudanças no YouTube podem quebrar o script. Comece atualizando o `yt-dlp` (`pipx upgrade yt-dlp`) e os cookies.

---

## 🇬🇧 English

**live-inicio** is a Linux Bash script that plays YouTube live streams (or videos) in `mpv`, up to 480p. On live streams it starts at a chosen point **without downloading what came before**, which helps on old PCs, mini PCs and the Raspberry Pi.

### ❓ The problem

- `mpv`'s `--start=` does not work well on live streams.
- With `--live-from-start`, `yt-dlp` downloads fragments from the beginning, wasting bandwidth, time and disk on long streams.

### 💡 The solution

The script reads the `x-head-seqnum` and `x-head-time-millis` headers, computes the fragment number (`sq`) for the requested time, downloads in parallel with `curl` and feeds `mpv` through FIFOs.

If one method fails, it tries the next:

1. **Fragments via curl** (live streams, formats 135 and 140).
2. **Already downloaded file** in the script folder, with the video ID in its name.
3. **mpv + yt-dlp**, with cookies and then without.

Incomplete fragments are discarded, expired URLs are renewed and downloading stops when the stream ends.

### 📋 Requirements

- **Bash**, **curl**, **mpv**, **yt-dlp**
- **Deno** (JavaScript runtime used by `yt-dlp`)
- **Python 3** (only for `cria_cookie.py`)
- Standard Linux tools (GNU coreutils, `find`, `awk`, `grep`, `sed`)

```bash
sudo apt update && sudo apt install mpv curl python3 pipx   # Debian, Ubuntu, Raspberry Pi OS
pipx install "yt-dlp[default]"
curl -fsSL https://deno.land/install.sh | sh
```

Make sure `yt-dlp` and `deno` are on your `PATH`.

### 🚀 Installation and usage

```bash
git clone https://github.com/pdropi/live-inicio.git
cd live-inicio
chmod +x live-inicio.sh

./live-inicio.sh "https://www.youtube.com/watch?v=EXAMPLE"        # live: near the live edge
./live-inicio.sh "https://www.youtube.com/watch?v=EXAMPLE" 7200   # from the 2-hour mark
```

In methods 2 and 3 the time is passed to `mpv --start` and may not work on live streams. Script messages are in Portuguese.

### 🍪 Cookies ("Sign in to confirm you're not a bot")

1. In a private window, log in to YouTube and open `https://www.youtube.com/robots.txt`.
2. Press F12, go to **Storage** (Firefox) or **Application** (Chrome) and open **Cookies**.
3. Copy the rows, paste them into `header.txt` in the project folder and close the private window.
4. Generate `cookies.txt` and delete `header.txt`:

```bash
python3 cria_cookie.py      # or: python3 cria_cookie.py other_file.txt
rm header.txt
```

The converter also accepts a `Cookie:` header and `"name": "value"` lines. The script works on a copy (`.cookies_uso.txt`) because `yt-dlp` rewrites the cookie file.

> ⚠️ Cookies give access to your account: **never** publish or commit them. Prefer a secondary account, since YouTube may ban accounts used with `yt-dlp`.

### ⚙️ Tuning and limitations

- `LOTE=2` downloads 2 video and 2 audio fragments in parallel. Faster machines can raise it.
- `FORMATO` sets the quality for method 3.
- In the curl method, seeking past what has been loaded may corrupt playback.
- YouTube changes can break the script. Start by updating `yt-dlp` (`pipx upgrade yt-dlp`) and your cookies.

---

## 📜 License

MIT License. Free for modification and redistribution.
