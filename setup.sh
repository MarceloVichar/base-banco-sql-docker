#!/usr/bin/env bash
#
# setup.sh — Instalação automatizada de Docker Engine + Docker Compose
#             para Linux Mint (baseado em Ubuntu/Debian)
#
# Uso:  chmod +x setup.sh && ./setup.sh
#
# Execute apenas uma vez por máquina. Após a instalação, use:
#   docker compose up -d     (subir os serviços)
#   docker compose down      (parar os serviços)
#
set -euo pipefail

# ──────────────────────────────────────────────────
# Cores para output
# ──────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

log_info()    { echo -e "${BLUE}[INFO]${NC}  $*"; }
log_ok()      { echo -e "${GREEN}[OK]${NC}    $*"; }
log_warn()    { echo -e "${YELLOW}[AVISO]${NC} $*"; }
log_error()   { echo -e "${RED}[ERRO]${NC}  $*"; }

# ──────────────────────────────────────────────────
# Verificação de privilégios
# ──────────────────────────────────────────────────
if [[ $EUID -eq 0 ]]; then
    log_error "Não execute este script como root (sudo ./setup.sh)."
    log_error "Execute como usuário normal: ./setup.sh"
    log_error "O script pedirá sudo quando necessário."
    exit 1
fi

log_info "Solicitando permissões de administrador..."
sudo -v || { log_error "Falha ao obter permissões sudo."; exit 1; }

# Manter sudo ativo durante a execução
while true; do sudo -n true; sleep 50; kill -0 "$$" || exit; done 2>/dev/null &
SUDO_KEEPALIVE_PID=$!
trap 'kill $SUDO_KEEPALIVE_PID 2>/dev/null' EXIT

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo ""
echo "╔══════════════════════════════════════════════════════╗"
echo "║   Instalação Docker + Banco de Dados                 ║"
echo "║   Linux Mint (baseado em Ubuntu)                     ║"
echo "╚══════════════════════════════════════════════════════╝"
echo ""

# ──────────────────────────────────────────────────
# 1. Detectar codename do Ubuntu base
# ──────────────────────────────────────────────────
log_info "Detectando distribuição..."

if [[ ! -f /etc/os-release ]]; then
    log_error "Arquivo /etc/os-release não encontrado. Distribuição não suportada."
    exit 1
fi

# shellcheck source=/dev/null
source /etc/os-release

CODENAME="${UBUNTU_CODENAME:-$VERSION_CODENAME}"

if [[ -z "$CODENAME" ]]; then
    log_error "Não foi possível detectar o codename do Ubuntu base."
    log_error "Verifique se está usando Linux Mint ou Ubuntu."
    exit 1
fi

log_ok "Distribuição: $PRETTY_NAME"
log_ok "Codename Ubuntu base: $CODENAME"

# Verificar arquitetura
ARCH="$(dpkg --print-architecture)"
log_ok "Arquitetura: $ARCH"

# ──────────────────────────────────────────────────
# 2. Remover versões antigas / conflitantes
# ──────────────────────────────────────────────────
log_info "Removendo pacotes antigos/conflitantes do Docker (se existirem)..."

CONFLICTING_PACKAGES=(
    docker.io
    docker-doc
    docker-compose
    docker-compose-v2
    podman-docker
    containerd
    runc
)

PACKAGES_TO_REMOVE=()
for pkg in "${CONFLICTING_PACKAGES[@]}"; do
    if dpkg -l "$pkg" &>/dev/null; then
        PACKAGES_TO_REMOVE+=("$pkg")
    fi
done

if [[ ${#PACKAGES_TO_REMOVE[@]} -gt 0 ]]; then
    log_warn "Removendo: ${PACKAGES_TO_REMOVE[*]}"
    sudo apt-get remove -y "${PACKAGES_TO_REMOVE[@]}" || true
    sudo apt-get autoremove -y || true
else
    log_ok "Nenhum pacote conflitante encontrado."
fi

# ──────────────────────────────────────────────────
# 3. Instalar dependências necessárias
# ──────────────────────────────────────────────────
log_info "Instalando dependências..."

DEPENDENCIES=(ca-certificates curl gnupg lsb-release)

for dep in "${DEPENDENCIES[@]}"; do
    if dpkg -s "$dep" &>/dev/null; then
        log_ok "$dep já está instalado."
    else
        log_info "Instalando $dep..."
        sudo apt-get update -qq
        sudo apt-get install -y "$dep"
        log_ok "$dep instalado."
    fi
done

# ──────────────────────────────────────────────────
# 4. Adicionar chave GPG oficial do Docker
# ──────────────────────────────────────────────────
log_info "Configurando chave GPG do Docker..."

sudo install -m 0755 -d /etc/apt/keyrings

if [[ -f /etc/apt/keyrings/docker.asc ]]; then
    log_warn "Chave GPG já existe. Atualizando..."
    sudo rm -f /etc/apt/keyrings/docker.asc
fi

sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc
log_ok "Chave GPG do Docker configurada."

# ──────────────────────────────────────────────────
# 5. Adicionar repositório apt do Docker
# ──────────────────────────────────────────────────
log_info "Adicionando repositório Docker..."

# Mint usa UBUNTU_CODENAME, garantir que usamos o codename correto
sudo tee /etc/apt/sources.list.d/docker.list > /dev/null <<EOF
deb [arch=${ARCH} signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu ${CODENAME} stable
EOF

log_ok "Repositório adicionado: docker.list"

log_info "Atualizando lista de pacotes..."
sudo apt-get update -qq
log_ok "Lista de pacotes atualizada."

# ──────────────────────────────────────────────────
# 6. Instalar Docker Engine + Docker Compose
# ──────────────────────────────────────────────────
log_info "Instalando Docker Engine, CLI, containerd, Buildx e Compose..."

sudo apt-get install -y \
    docker-ce \
    docker-ce-cli \
    containerd.io \
    docker-buildx-plugin \
    docker-compose-plugin

log_ok "Docker Engine e plugins instalados."

# ──────────────────────────────────────────────────
# 7. Configurar grupo docker e permissões
# ──────────────────────────────────────────────────
log_info "Configurando permissões do Docker..."

if ! getent group docker &>/dev/null; then
    sudo groupadd docker
    log_ok "Grupo 'docker' criado."
else
    log_ok "Grupo 'docker' já existe."
fi

if id -nG "$USER" | grep -qw docker; then
    log_ok "Usuário '$USER' já pertence ao grupo 'docker'."
else
    sudo usermod -aG docker "$USER"
    log_ok "Usuário '$USER' adicionado ao grupo 'docker'."
fi

# Corrigir permissões do diretório .docker se existir
if [[ -d "$HOME/.docker" ]]; then
    sudo chown "$USER":"$USER" "$HOME/.docker" -R
    sudo chmod g+rwx "$HOME/.docker" -R
    log_ok "Permissões de ~/.docker corrigidas."
fi

# ──────────────────────────────────────────────────
# 8. Habilitar Docker na inicialização + iniciar
# ──────────────────────────────────────────────────
log_info "Habilitando Docker para iniciar com o sistema..."

sudo systemctl enable docker.service
sudo systemctl enable containerd.service
log_ok "Docker habilitado no boot."

log_info "Iniciando serviço Docker..."
sudo systemctl start docker
log_ok "Docker iniciado."

# ──────────────────────────────────────────────────
# 9. Verificar instalação
# ──────────────────────────────────────────────────
echo ""
log_info "Verificando instalação..."

DOCKER_VERSION="$(docker --version 2>/dev/null || echo 'não encontrado')"
COMPOSE_VERSION="$(docker compose version 2>/dev/null || echo 'não encontrado')"

log_ok "Docker:  $DOCKER_VERSION"
log_ok "Compose: $COMPOSE_VERSION"

log_info "Testando com hello-world..."
if sg docker -c "docker run --rm hello-world" &>/dev/null; then
    log_ok "Docker está funcionando corretamente!"
else
    log_error "Falha ao executar hello-world. Verifique os logs: sudo journalctl -u docker"
    exit 1
fi

# ──────────────────────────────────────────────────
# Resumo final
# ──────────────────────────────────────────────────
echo ""
echo "╔══════════════════════════════════════════════════════╗"
echo "║              INSTALAÇÃO CONCLUÍDA!                   ║"
echo "╠══════════════════════════════════════════════════════╣"
echo "║                                                      ║"
echo "║  Docker:    $DOCKER_VERSION"
echo "║  Compose:   $COMPOSE_VERSION"
echo "║                                                      ║"
echo "║  Ativando grupo docker no terminal atual...          ║"
echo "║  (ao sair deste shell, você retorna ao anterior)     ║"
echo "║                                                      ║"
echo "║  Na pasta do projeto, execute:                       ║"
echo "║     docker compose up -d                             ║"
echo "║                                                      ║"
echo "║  Consulte o README.md para mais detalhes.            ║"
echo "║                                                      ║"
echo "╚══════════════════════════════════════════════════════╝"
echo ""

log_ok "Entrando em shell com grupo 'docker' ativo..."
exec newgrp docker
