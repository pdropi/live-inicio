#!/usr/bin/env python3
# uso: python3 cria_cookie.py [arquivo_de_entrada]   (padrão: header.txt)
# Aceita: cabeçalho "Cookie: a=1; b=2", tabela copiada (nome<TAB>valor) ou linhas "nome": "valor"
import os, re, sys

entrada = sys.argv[1] if len(sys.argv) > 1 else "header.txt"
NOME = re.compile(r"^[A-Za-z0-9_\-]+$")
cookies = {}

def guardar(nome, valor):
    nome, valor = nome.strip().strip('"'), valor.strip().rstrip(",").strip('"')
    if NOME.match(nome) and valor:
        cookies[nome] = valor

for linha in open(entrada, encoding="utf-8-sig"):
    linha = linha.strip()
    if not linha or linha.startswith("# "):
        continue
    campos = linha.split("\t")
    if len(campos) == 7:                                  # já está em formato Netscape
        guardar(campos[5], campos[6])
    elif len(campos) >= 2:                                # tabela: nome, valor, ...
        guardar(campos[0], campos[1])
    elif re.match(r'^"?[A-Za-z0-9_\-]+"?\s*:\s*"', linha):  # "nome": "valor"
        guardar(*linha.split(":", 1))
    else:                                                 # cabeçalho Cookie
        for par in re.sub(r"(?i)^cookie:", "", linha).split(";"):
            nome, _, valor = par.partition("=")
            guardar(nome, valor)

if not cookies:
    sys.exit("Nenhum cookie reconhecido; cookies.txt não foi alterado.")

fd = os.open("cookies.txt", os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
with os.fdopen(fd, "w", newline="\n") as f:
    f.write("# Netscape HTTP Cookie File\n")
    for nome, valor in cookies.items():
        f.write("\t".join([".youtube.com", "TRUE", "/", "TRUE", "2147483647", nome, valor]) + "\n")

print(f"{len(cookies)} cookies gravados: {', '.join(cookies)}")
faltam = [c for c in ("LOGIN_INFO", "SID", "SAPISID", "__Secure-3PSID") if c not in cookies]
if faltam:
    print("ATENÇÃO, faltam:", ", ".join(faltam))
