#!/usr/bin/env bash
# InstalAI - instala ou atualiza o painel num servidor Linux com Docker.
#
#   curl -fsSLO https://github.com/sklvegana/instalai/releases/latest/download/instalar.sh
#   sudo bash instalar.sh                 # primeira vez: pergunta o domínio e gera as chaves
#   sudo bash instalar.sh                 # de novo, na mesma pasta: atualiza para a versão mais nova
#
# Opções: --versao vAAAA.MM.DD (instala uma versão específica)   --pasta /opt/instalai (padrão)
set -euo pipefail

REPO="sklvegana/instalai"
PASTA="/opt/instalai"
VERSAO_PEDIDA=""
while [ $# -gt 0 ]; do
  case "$1" in
    --versao) VERSAO_PEDIDA="$2"; shift 2 ;;
    --pasta)  PASTA="$2"; shift 2 ;;
    -h|--help) sed -n '2,9p' "$0"; exit 0 ;;
    *) echo "Opção desconhecida: $1" >&2; exit 2 ;;
  esac
done

erro() { echo "ERRO: $*" >&2; exit 1; }
passo() { echo; echo "==> $*"; }
segredo() { head -c 48 /dev/urandom | base64 | tr -d '/+=\n' | head -c "${1:-48}"; }

[ "$(id -u)" = 0 ] || erro "rode como root (sudo bash instalar.sh)."
command -v docker >/dev/null || erro "Docker não encontrado. Instale: https://docs.docker.com/engine/install/"
docker compose version >/dev/null 2>&1 || erro "Docker Compose v2 não encontrado (comando 'docker compose')."
command -v curl >/dev/null || erro "curl não encontrado."
command -v sha256sum >/dev/null || erro "sha256sum não encontrado."

case "$(uname -m)" in
  x86_64|amd64) ARQ=amd64 ;;
  aarch64|arm64) ARQ=arm64 ;;
  *) erro "arquitetura $(uname -m) não suportada (só x86-64 e ARM64)." ;;
esac

if [ -n "$VERSAO_PEDIDA" ]; then
  BASE="https://github.com/$REPO/releases/download/$VERSAO_PEDIDA"
else
  BASE="https://github.com/$REPO/releases/latest/download"
fi

mkdir -p "$PASTA/certificados"
chmod 700 "$PASTA"
cd "$PASTA"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

passo "Baixando o pacote ($ARQ)"
curl -fsSL "$BASE/SHA256SUMS" -o "$TMP/SHA256SUMS" || erro "não consegui baixar $BASE/SHA256SUMS"
VERSAO="$(sed -n 's/^# versao: *//p' "$TMP/SHA256SUMS" | head -n1)"
[ -n "$VERSAO" ] || erro "SHA256SUMS sem a linha '# versao:'."
for f in "instalai-painel-$ARQ.tar.gz" docker-compose.yml; do
  curl -fSL --progress-bar "$BASE/$f" -o "$TMP/$f" || erro "não consegui baixar $f"
done
( cd "$TMP" && grep -E " (instalai-painel-$ARQ\.tar\.gz|docker-compose\.yml)$" SHA256SUMS | sha256sum -c --quiet - ) \
  || erro "o arquivo baixado não confere com o SHA256SUMS (download corrompido ou alterado)."
echo "Versão $VERSAO conferida."

passo "Carregando a imagem do painel"
gunzip -c "$TMP/instalai-painel-$ARQ.tar.gz" | docker load
docker image inspect "instalai/painel:$VERSAO" >/dev/null 2>&1 || erro "a imagem instalai/painel:$VERSAO não apareceu."
install -m 644 "$TMP/docker-compose.yml" docker-compose.yml

if [ ! -f painel.env ]; then
  passo "Primeira instalação"
  echo "O painel precisa de um nome no DNS apontando para este servidor (ex.: instalai.suaempresa.com.br)."
  read -rp "Domínio do painel: " DOMINIO
  DOMINIO="$(echo "$DOMINIO" | tr 'A-Z' 'a-z' | tr -d ' ')"
  echo "$DOMINIO" | grep -Eq '^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$' \
    || erro "domínio inválido: $DOMINIO"
  read -rp "Nome da empresa: " EMPRESA
  EMPRESA="${EMPRESA:-Minha Empresa}"
  read -rp "Porta HTTPS no servidor [443]: " PORTA_HTTPS
  PORTA_HTTPS="${PORTA_HTTPS:-443}"
  read -rp "Porta HTTP no servidor [80]: " PORTA_HTTP
  PORTA_HTTP="${PORTA_HTTP:-80}"
  echo
  echo "Certificado HTTPS:"
  echo "  1) Automático (Let's Encrypt). O domínio precisa ser público e as portas 80 e 443 deste servidor"
  echo "     precisam estar abertas para a internet."
  echo "  2) Meu certificado. Coloque certificado.pem (com a cadeia) e chave.pem em $PASTA/certificados."
  read -rp "Escolha [1]: " MODO
  MODO="${MODO:-1}"
  if [ "$MODO" = 1 ]; then
    read -rp "E-mail para avisos do Let's Encrypt (opcional): " EMAIL_ACME
    cat > Caddyfile <<'EOF'
{
	email {$EMAIL_ACME}
}
{$DOMINIO} {
	encode gzip
	reverse_proxy 172.31.70.20:8000
}
EOF
    [ -n "${EMAIL_ACME:-}" ] || sed -i '/^{$/,/^}$/d' Caddyfile
  else
    EMAIL_ACME=""
    cat > Caddyfile <<'EOF'
{$DOMINIO} {
	tls /certs/certificado.pem /certs/chave.pem
	encode gzip
	reverse_proxy 172.31.70.20:8000
}
EOF
    [ -f certificados/certificado.pem ] && [ -f certificados/chave.pem ] \
      || echo "AVISO: coloque certificado.pem e chave.pem em $PASTA/certificados e rode: docker compose restart proxy"
  fi
  if [ "$PORTA_HTTPS" = 443 ]; then URL="https://$DOMINIO"; else URL="https://$DOMINIO:$PORTA_HTTPS"; fi

  SENHA_ADMIN="$(segredo 20)"
  umask 077
  cat > painel.env <<EOF
# Gerado pelo instalar.sh em $(date -u +%Y-%m-%d). Guia de cada variável: README do repositório $REPO.
# Chave que o aplicativo das máquinas usa (vai no instalador do app). Ao trocar, gere o app de novo.
API_KEY=$(segredo 48)
# Chave própria do serviço das máquinas (Spooler)
SPOOLER_API_KEY=$(segredo 48)
SESSION_SECRET=$(segredo 48)
# Login local de emergência do painel
ADMIN_USER=admin
ADMIN_PASS=$SENHA_ADMIN
SECURE_COOKIES=1
ENABLE_DOCS=0
ORG_NAME=$EMPRESA
ADMIN_GROUPS=INSTALAI-ADMIN
TIMEZONE=America/Sao_Paulo
# Active Directory (opcional, LDAPS). Preencha e rode: docker compose up -d
LDAP_SERVER=
LDAP_USER=
LDAP_PASSWORD=
SEARCH_BASE=
LDAP_CA_FILE=
ENABLE_CLIENT_AD_LOGIN=0
ENABLE_PANEL_AD_LOGIN=1
SYNC_INTERVAL_MINUTES=60
WAPT_SYNC_MINUTES=0
EOF
  chmod 600 painel.env
  umask 022
  cat > .env <<EOF
DOMINIO=$DOMINIO
URL_PUBLICA=$URL
EMAIL_ACME=${EMAIL_ACME:-}
PORTA_HTTP=$PORTA_HTTP
PORTA_HTTPS=$PORTA_HTTPS
VERSAO=$VERSAO
EOF
  chmod 600 .env
  PRIMEIRA=1
else
  passo "Atualizando a instalação existente em $PASTA"
  sed -i "s/^VERSAO=.*/VERSAO=$VERSAO/" .env
  PRIMEIRA=0
fi

passo "Subindo"
docker compose up -d --remove-orphans
URL="$(sed -n 's/^URL_PUBLICA=//p' .env)"

echo
echo "Pronto: InstalAI $VERSAO em $URL/admin"
if [ "$PRIMEIRA" = 1 ]; then
  echo
  echo "  Usuário: admin"
  echo "  Senha:   $SENHA_ADMIN"
  echo "  (anote agora; ela fica só em $PASTA/painel.env)"
  echo
  echo "Próximo passo: gere sua chave de teste em https://licencas.cybercon.com.br/trial"
  echo "usando o domínio $DOMINIO e cole em Licença, no painel."
fi
echo "Imagens antigas podem ser apagadas com: docker image prune"
