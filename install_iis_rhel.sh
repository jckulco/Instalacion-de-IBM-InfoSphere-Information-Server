#!/usr/bin/env bash
################################################################################
# IBM InfoSphere Information Server v11.7.1.6 - Instalador Automatizado RHEL
# 
# Descripción:
#   Script unificado para preparar e instalar IBM InfoSphere Information Server
#   en sistemas RHEL 9.x, Rocky Linux 9.x, AlmaLinux 9.x o CentOS Stream 9.
#
# Funcionalidades:
#   1. Configuración del sistema (firewall, SELinux, límites, PAM)
#   2. Configuración de red (hostname, /etc/hosts)
#   3. Parámetros del kernel (sysctl)
#   4. Instalación de dependencias y librerías
#   5. Configuración de repositorios (con fallback a CentOS Stream)
#   6. Ejecución del instalador IIS con entorno limpio
#
# Uso:
#   sudo ./install_iis_rhel.sh [--install-only /ruta/al/instalador]
#
# Autor: Automatización IIS
# Versión: 2.0.0
# Fecha: 2026-07-14
################################################################################

set -euo pipefail

# ============================================================================
# CONFIGURACIÓN GLOBAL
# ============================================================================

readonly SCRIPT_VERSION="2.0.0"
readonly SCRIPT_NAME="$(basename "$0")"
readonly LOG_DIR="/var/log/iis-installer"
readonly LOG_FILE="${LOG_DIR}/install-$(date +%Y%m%d-%H%M%S).log"
readonly BACKUP_DIR="/root/iis-backups-$(date +%Y%m%d-%H%M%S)"

# Colores para output
readonly RED='\033[0;31m'
readonly GREEN='\033[0;32m'
readonly YELLOW='\033[1;33m'
readonly BLUE='\033[0;34m'
readonly NC='\033[0m' # No Color

# Flags de ejecución
INSTALL_ONLY=0
INSTALLER_PATH=""
USE_CENTOS_REPOS=0

# ============================================================================
# FUNCIONES DE UTILIDAD
# ============================================================================

log() {
    local level="$1"
    shift
    local message="$*"
    local timestamp="$(date '+%Y-%m-%d %H:%M:%S')"
    echo "[${timestamp}] [${level}] ${message}" | tee -a "${LOG_FILE}"
}

log_info() {
    echo -e "${BLUE}ℹ${NC} $*" | tee -a "${LOG_FILE}"
}

log_success() {
    echo -e "${GREEN}✓${NC} $*" | tee -a "${LOG_FILE}"
}

log_warning() {
    echo -e "${YELLOW}⚠${NC} $*" | tee -a "${LOG_FILE}"
}

log_error() {
    echo -e "${RED}✗${NC} $*" | tee -a "${LOG_FILE}"
}

print_header() {
    local title="$1"
    echo "" | tee -a "${LOG_FILE}"
    echo "═══════════════════════════════════════════════════════════════" | tee -a "${LOG_FILE}"
    echo "  ${title}" | tee -a "${LOG_FILE}"
    echo "═══════════════════════════════════════════════════════════════" | tee -a "${LOG_FILE}"
}

print_section() {
    local title="$1"
    echo "" | tee -a "${LOG_FILE}"
    echo "───────────────────────────────────────────────────────────────" | tee -a "${LOG_FILE}"
    echo "  ${title}" | tee -a "${LOG_FILE}"
    echo "───────────────────────────────────────────────────────────────" | tee -a "${LOG_FILE}"
}

check_root() {
    if [[ ${EUID:-0} -ne 0 ]]; then
        log_error "Este script debe ejecutarse como root o con sudo"
        exit 1
    fi
}

create_backup() {
    local file="$1"
    if [[ -f "${file}" ]]; then
        local backup_file="${BACKUP_DIR}/$(basename "${file}").$(date +%Y%m%d-%H%M%S)"
        mkdir -p "${BACKUP_DIR}"
        cp -a "${file}" "${backup_file}"
        log_info "Backup creado: ${backup_file}"
    fi
}

# ============================================================================
# DETECCIÓN DEL SISTEMA
# ============================================================================

detect_system() {
    print_section "Detección del Sistema"
    
    if [[ ! -f /etc/os-release ]]; then
        log_error "No se pudo detectar el sistema operativo (/etc/os-release no existe)"
        exit 1
    fi
    
    source /etc/os-release
    
    readonly OS_ID="${ID:-unknown}"
    readonly OS_VERSION="${VERSION_ID:-unknown}"
    readonly OS_NAME="${NAME:-unknown}"
    readonly ARCH="$(uname -m)"
    
    log_info "Sistema Operativo: ${OS_NAME}"
    log_info "ID: ${OS_ID}"
    log_info "Versión: ${OS_VERSION}"
    log_info "Arquitectura: ${ARCH}"
    
    # Validar arquitectura
    if [[ "${ARCH}" != "x86_64" ]]; then
        log_error "Arquitectura no soportada: ${ARCH}. Se requiere x86_64"
        exit 1
    fi
    
    # Validar sistema operativo
    case "${OS_ID}" in
        rhel|rocky|almalinux|centos)
            if [[ ! "${OS_VERSION}" =~ ^9\. ]]; then
                log_warning "Versión ${OS_VERSION} no ha sido completamente probada. Se recomienda versión 9.x"
            fi
            ;;
        *)
            log_error "Sistema operativo no soportado: ${OS_ID}"
            log_error "Sistemas soportados: RHEL 9.x, Rocky Linux 9.x, AlmaLinux 9.x, CentOS Stream 9"
            exit 1
            ;;
    esac
}

# ============================================================================
# CONFIGURACIÓN DE FIREWALL Y SELINUX
# ============================================================================

configure_firewall_selinux() {
    print_section "Configuración de Firewall y SELinux"
    
    # Deshabilitar firewalld
    log_info "Deteniendo y deshabilitando firewalld..."
    if systemctl is-active --quiet firewalld; then
        systemctl stop firewalld || true
    fi
    systemctl disable firewalld 2>/dev/null || true
    log_success "Firewalld deshabilitado"
    
    # Configurar SELinux
    log_info "Configurando SELinux en modo disabled..."
    create_backup "/etc/selinux/config"
    
    if [[ -f /etc/selinux/config ]]; then
        if grep -Eq '^[[:space:]]*SELINUX=' /etc/selinux/config; then
            sed -i -E 's/^[[:space:]]*SELINUX=.*/SELINUX=disabled/' /etc/selinux/config
        else
            echo 'SELINUX=disabled' >> /etc/selinux/config
        fi
        log_success "SELinux configurado como disabled (requiere reinicio)"
    else
        log_warning "Archivo /etc/selinux/config no encontrado"
    fi
}

# ============================================================================
# CONFIGURACIÓN DE LÍMITES DEL SISTEMA
# ============================================================================

configure_system_limits() {
    print_section "Configuración de Límites del Sistema"
    
    log_info "Configurando /etc/security/limits.conf..."
    create_backup "/etc/security/limits.conf"
    
    # Eliminar entradas duplicadas si existen
    sed -i -E \
        -e '/^\*[[:space:]]+soft[[:space:]]+nofile[[:space:]]+10240$/d' \
        -e '/^\*[[:space:]]+hard[[:space:]]+nofile[[:space:]]+10240$/d' \
        -e '/^\*[[:space:]]+soft[[:space:]]+nproc[[:space:]]+unlimited$/d' \
        -e '/^\*[[:space:]]+hard[[:space:]]+nproc[[:space:]]+unlimited$/d' \
        /etc/security/limits.conf
    
    # Agregar límites
    cat >> /etc/security/limits.conf <<'EOF'

# ===== Límites para IBM InfoSphere Information Server =====
* soft nofile 10240
* hard nofile 10240
* soft nproc  unlimited
* hard nproc  unlimited
# ===== Fin límites IIS =====
EOF
    
    log_success "Límites del sistema configurados"
}

# ============================================================================
# CONFIGURACIÓN DE PAM
# ============================================================================

configure_pam() {
    print_section "Configuración de PAM"
    
    log_info "Configurando /etc/pam.d/other..."
    create_backup "/etc/pam.d/other"
    
    cat > /etc/pam.d/other <<'EOF'
#%PAM-1.0
auth     required       pam_unix.so
account  required       pam_unix.so
password required       pam_unix.so
session  required       pam_unix.so
EOF
    
    log_success "PAM configurado"
}

# ============================================================================
# CONFIGURACIÓN DE RED
# ============================================================================

configure_network() {
    print_section "Configuración de Red"
    
    # Configurar hostname
    log_info "Configurando hostname..."
    local hostname_input
    read -rp "Ingresa el hostname completo (ej. srv-iis-01.dominio.local): " hostname_input
    hostname_input="${hostname_input// /}"
    
    # Validar hostname
    if ! [[ "${hostname_input}" =~ ^[A-Za-z0-9.-]{1,253}$ ]] || \
       [[ "${hostname_input}" =~ ^- ]] || [[ "${hostname_input}" =~ -$ ]]; then
        log_error "Hostname inválido: ${hostname_input}"
        exit 1
    fi
    
    hostnamectl set-hostname "${hostname_input}"
    log_success "Hostname configurado: ${hostname_input}"
    
    # Detectar IP
    log_info "Detectando dirección IP principal..."
    local server_ip
    server_ip="$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="src"){print $(i+1); exit}}' || true)"
    
    if [[ -z "${server_ip}" ]]; then
        server_ip="$(hostname -I 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i ~ /^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$/){print $i; exit}}' || true)"
    fi
    
    if [[ -z "${server_ip}" ]]; then
        log_error "No se pudo detectar la dirección IP del servidor"
        exit 1
    fi
    
    log_info "IP detectada: ${server_ip}"
    
    # Actualizar /etc/hosts
    log_info "Actualizando /etc/hosts..."
    create_backup "/etc/hosts"
    
    # Crear archivo temporal limpio
    local tmp_hosts
    tmp_hosts="$(mktemp)"
    
    # Eliminar entradas previas del hostname e IP
    local hostname_esc="${hostname_input//./\\.}"
    local ip_esc="${server_ip//./\\.}"
    sed -E "/(^|[[:space:]])${hostname_esc}([[:space:]]|\$)/d" /etc/hosts | \
    sed -E "/^${ip_esc}[[:space:]]/d" > "${tmp_hosts}"
    
    # Insertar nueva entrada después de ::1
    awk -v ip="${server_ip}" -v hn="${hostname_input}" '
        BEGIN{done=0}
        {
            print
            if ($0 ~ /^::1[[:space:]]/ && !done) {
                print ip " " hn
                done=1
            }
        }
        END{
            if (!done) print ip " " hn
        }
    ' "${tmp_hosts}" > /etc/hosts
    
    rm -f "${tmp_hosts}"
    log_success "Archivo /etc/hosts actualizado"
}

# ============================================================================
# CONFIGURACIÓN DE PARÁMETROS DEL KERNEL
# ============================================================================

configure_kernel_parameters() {
    print_section "Configuración de Parámetros del Kernel"
    
    log_info "Configurando parámetros sysctl..."
    local ram_gb
    read -rp "Ingresa la memoria RAM del servidor en GB (número entero): " ram_gb
    
    if ! [[ "${ram_gb}" =~ ^[0-9]+$ ]] || [[ "${ram_gb}" -le 0 ]]; then
        log_error "Valor inválido para RAM: ${ram_gb}"
        exit 1
    fi
    
    log_info "RAM configurada: ${ram_gb} GB"
    
    # Calcular valores
    local bytes_per_gib=1073741824
    local msgmni=$((ram_gb * 1024))
    local semmni=$((ram_gb * 256))
    local shmmni=$((ram_gb * 256))
    local shmmax=$((ram_gb * bytes_per_gib))
    
    create_backup "/etc/sysctl.conf"
    
    # Eliminar configuraciones previas
    sed -i -E \
        -e '/^kernel\.msgmax=/d' \
        -e '/^kernel\.msgmnb=/d' \
        -e '/^kernel\.msgmni=/d' \
        -e '/^kernel\.randomize_va_space=/d' \
        -e '/^kernel\.sem=/d' \
        -e '/^kernel\.shmall=/d' \
        -e '/^kernel\.shmmax=/d' \
        -e '/^kernel\.shmmni=/d' \
        /etc/sysctl.conf
    
    # Agregar nuevas configuraciones
    cat >> /etc/sysctl.conf <<EOF

# ===== Parámetros del Kernel para IIS (${ram_gb} GB RAM) =====
# Generado: $(date)
kernel.msgmax=65536
kernel.msgmnb=65536
kernel.msgmni=${msgmni}
kernel.randomize_va_space=0
kernel.sem=250 256000 32 ${semmni}
kernel.shmall=4294967296
kernel.shmmax=${shmmax}
kernel.shmmni=${shmmni}
# ===== Fin parámetros IIS =====
EOF
    
    # Aplicar cambios
    sysctl -p >/dev/null 2>&1
    log_success "Parámetros del kernel configurados y aplicados"
}

# ============================================================================
# CONFIGURACIÓN DE DNS
# ============================================================================

ensure_dns() {
    log_info "Verificando resolución DNS..."
    local dns_ok=0
    
    if command -v dig >/dev/null 2>&1; then
        if dig +time=2 +tries=1 mirrorlist.centos.org A >/dev/null 2>&1; then
            dns_ok=1
        fi
    else
        if ping -c1 -W1 mirrorlist.centos.org >/dev/null 2>&1; then
            dns_ok=1
        fi
    fi
    
    if [[ ${dns_ok} -eq 1 ]]; then
        log_success "DNS funciona correctamente"
    else
        log_warning "DNS no resuelve correctamente. Configurando DNS públicos..."
        create_backup "/etc/resolv.conf"
        cat > /etc/resolv.conf <<'EOF'
nameserver 8.8.8.8
nameserver 1.1.1.1
options attempts:1 timeout:2
EOF
        log_success "DNS configurado con servidores públicos"
    fi
}

# ============================================================================
# CONFIGURACIÓN DE DNF
# ============================================================================

configure_dnf() {
    log_info "Optimizando configuración de DNF..."
    mkdir -p /etc/dnf
    
    if [[ ! -f /etc/dnf/dnf.conf ]] || ! grep -q '^\[main\]' /etc/dnf/dnf.conf; then
        echo "[main]" > /etc/dnf/dnf.conf
    fi
    
    # Agregar configuraciones si no existen
    grep -q '^fastestmirror=' /etc/dnf/dnf.conf || echo "fastestmirror=True" >> /etc/dnf/dnf.conf
    grep -q '^max_parallel_downloads=' /etc/dnf/dnf.conf || echo "max_parallel_downloads=10" >> /etc/dnf/dnf.conf
    grep -q '^ip_resolve=' /etc/dnf/dnf.conf || echo "ip_resolve=4" >> /etc/dnf/dnf.conf
    grep -q '^timeout=' /etc/dnf/dnf.conf || echo "timeout=30" >> /etc/dnf/dnf.conf
    grep -q '^retries=' /etc/dnf/dnf.conf || echo "retries=3" >> /etc/dnf/dnf.conf
    
    log_success "DNF configurado"
}

# ============================================================================
# GESTIÓN DE REPOSITORIOS
# ============================================================================

dnf_cmd() {
    if [[ "${USE_CENTOS_REPOS}" -eq 1 ]]; then
        command dnf --disableplugin=subscription-manager \
                    --disablerepo="*" \
                    --enablerepo="centos-stream-*" "$@"
    else
        command dnf "$@"
    fi
}

check_rhel_subscription() {
    log_info "Verificando suscripción RHEL..."
    local has_subscription=0
    
    if command -v subscription-manager >/dev/null 2>&1; then
        if subscription-manager status &>/dev/null; then
            if subscription-manager status 2>/dev/null | grep -qi "Overall Status: *Current"; then
                has_subscription=1
            fi
        fi
    fi
    
    if [[ ${has_subscription} -eq 1 ]]; then
        log_success "Suscripción RHEL activa detectada"
        dnf -qy install dnf-plugins-core || true
        dnf config-manager --set-enabled "codeready-builder-for-rhel-9-${ARCH}-rpms" 2>/dev/null || true
    else
        log_warning "Sin suscripción RHEL activa. Configurando repositorios CentOS Stream..."
        USE_CENTOS_REPOS=1
        configure_centos_repos
    fi
}

configure_centos_repos() {
    log_info "Desactivando plugin subscription-manager..."
    mkdir -p /etc/dnf/plugins
    create_backup "/etc/dnf/plugins/subscription-manager.conf"
    
    cat > /etc/dnf/plugins/subscription-manager.conf <<'EOF'
[main]
enabled=0
EOF
    
    log_info "Deshabilitando repositorios existentes..."
    dnf config-manager --set-disabled \* 2>/dev/null || true
    
    log_info "Configurando repositorios CentOS Stream 9..."
    local mirror_base="http://mirror.stream.centos.org/9-stream"
    
    cat > /etc/yum.repos.d/centos-stream-iis.repo <<EOF
[centos-stream-baseos]
name=CentOS Stream 9 - BaseOS
baseurl=${mirror_base}/BaseOS/\$basearch/os/
enabled=1
gpgcheck=0
priority=1
skip_if_unavailable=1

[centos-stream-appstream]
name=CentOS Stream 9 - AppStream
baseurl=${mirror_base}/AppStream/\$basearch/os/
enabled=1
gpgcheck=0
priority=1
skip_if_unavailable=1

[centos-stream-crb]
name=CentOS Stream 9 - CRB
baseurl=${mirror_base}/CRB/\$basearch/os/
enabled=1
gpgcheck=0
priority=1
skip_if_unavailable=1
EOF
    
    log_success "Repositorios CentOS Stream configurados"
}

enable_powertools_crb() {
    log_info "Habilitando repositorios CRB/PowerTools..."
    dnf -qy install dnf-plugins-core 2>/dev/null || true
    dnf config-manager --set-enabled crb 2>/dev/null || true
    dnf config-manager --set-enabled powertools 2>/dev/null || true
}

configure_repositories() {
    print_section "Configuración de Repositorios"
    
    case "${OS_ID}" in
        rhel)
            check_rhel_subscription
            ;;
        rocky|almalinux|centos)
            enable_powertools_crb
            ;;
    esac
    
    log_info "Limpiando caché de DNF..."
    dnf_cmd clean all || true
    rm -rf /var/cache/dnf/* 2>/dev/null || true
    
    log_info "Actualizando sistema..."
    dnf_cmd -y update || true
    
    log_info "Generando caché de metadatos..."
    dnf_cmd makecache || true
    
    log_success "Repositorios configurados correctamente"
}

# ============================================================================
# INSTALACIÓN DE DEPENDENCIAS
# ============================================================================

install_dependencies() {
    print_section "Instalación de Dependencias"
    
    log_info "Instalando paquetes base..."
    
    local base_packages=(
        glibc
        libXp libXau libXext libX11 libxcb libXmu libXtst
        libnsl
        elfutils elfutils-libs
        gcc gcc-c++
        libgcc libstdc++ libaio
        nss-softokn-freebl
        perl-Net-Ping
        bc lsof net-tools
        ed unzip chkconfig
        ksh
    )
    
    local installed=()
    local failed=()
    
    for pkg in "${base_packages[@]}"; do
        log_info "Instalando: ${pkg}"
        if dnf_cmd -q install -y "${pkg}" --setopt=tsflags=nodocs --allowerasing 2>/dev/null; then
            installed+=("${pkg}")
        else
            failed+=("${pkg}")
            log_warning "No se pudo instalar: ${pkg}"
        fi
    done
    
    if (( ${#installed[@]} > 0 )); then
        log_success "Paquetes instalados: ${#installed[@]}"
    fi
    
    if (( ${#failed[@]} > 0 )); then
        log_warning "Paquetes no disponibles: ${failed[*]}"
    fi
}

handle_openssl_fips() {
    log_info "Verificando proveedor FIPS de OpenSSL..."
    
    if rpm -q openssl-fips-provider-so >/dev/null 2>&1; then
        log_warning "Detectado paquete FIPS de RHEL, intentando swap..."
        
        if dnf_cmd -y swap --allowerasing openssl-fips-provider-so openssl-fips-provider 2>/dev/null; then
            log_success "Swap FIPS completado"
        else
            log_warning "Swap FIPS falló, intentando instalación directa..."
            dnf -y install --best --allowerasing openssl-fips-provider 2>/dev/null || true
        fi
        
        dnf clean packages 2>/dev/null || true
    fi
}

install_pam_multilib() {
    log_info "Instalando PAM (64-bit y 32-bit)..."
    
    if ! dnf_cmd -y --disableexcludes=all install --best --allowerasing pam pam.i686; then
        log_error "Falló la instalación de PAM multilib"
        exit 1
    fi
    
    # Verificar instalación
    if ! rpm -q pam >/dev/null 2>&1; then
        log_error "PAM (x86_64) no está instalado"
        exit 1
    fi
    
    if ! rpm -q pam.i686 >/dev/null 2>&1; then
        log_error "PAM (i686) no está instalado"
        exit 1
    fi
    
    log_success "PAM multilib instalado correctamente"
    
    # Actualizar caché del enlazador
    /sbin/ldconfig
    
    # Verificar libpam.so.0
    log_info "Verificando libpam.so.0..."
    if /sbin/ldconfig -p | grep -q 'libpam\.so\.0'; then
        log_success "libpam.so.0 disponible en el sistema"
    else
        log_warning "libpam.so.0 no aparece en caché (puede requerir reinicio)"
    fi
    
    # Mostrar ubicaciones
    if [[ -f /usr/lib64/libpam.so.0 ]]; then
        log_info "64-bit: $(ls -lh /usr/lib64/libpam.so.0*)"
    fi
    if [[ -f /usr/lib/libpam.so.0 ]]; then
        log_info "32-bit: $(ls -lh /usr/lib/libpam.so.0*)"
    fi
}

# ============================================================================
# EJECUCIÓN DEL INSTALADOR IIS
# ============================================================================

run_iis_installer() {
    print_section "Ejecución del Instalador IIS"
    
    if [[ -z "${INSTALLER_PATH}" ]]; then
        log_error "No se especificó la ruta del instalador"
        exit 1
    fi
    
    if [[ ! -f "${INSTALLER_PATH}" ]]; then
        log_error "El instalador no existe: ${INSTALLER_PATH}"
        exit 1
    fi
    
    if [[ ! -x "${INSTALLER_PATH}" ]]; then
        log_warning "El instalador no es ejecutable, aplicando permisos..."
        chmod +x "${INSTALLER_PATH}"
    fi
    
    log_info "Preparando entorno limpio para el instalador..."
    log_info "Instalador: ${INSTALLER_PATH}"
    
    # PATH mínimo
    local min_path="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
    
    log_info "Ejecutando instalador con entorno limpio..."
    
    # Ejecutar con entorno limpio
    /usr/bin/env -i \
        PATH="${min_path}" \
        HOME="${HOME:-/root}" \
        LANG="en_US.UTF-8" \
        LC_ALL="en_US.UTF-8" \
        IBM_JAVA_OPTIONS="" \
        /bin/bash -c '
            set -euo pipefail
            umask 022
            
            # Verificar que no haya funciones exportadas
            if env | grep -q "^BASH_FUNC_"; then
                echo "ERROR: Funciones BASH_FUNC_* detectadas en el entorno"
                env | grep "^BASH_FUNC_"
                exit 1
            fi
            
            exec "$0" "$@"
        ' "${INSTALLER_PATH}" "$@"
    
    local exit_code=$?
    
    if [[ ${exit_code} -eq 0 ]]; then
        log_success "Instalador ejecutado correctamente"
    else
        log_error "El instalador finalizó con código de error: ${exit_code}"
        exit ${exit_code}
    fi
}

# ============================================================================
# RESUMEN Y VERIFICACIÓN FINAL
# ============================================================================

print_summary() {
    print_header "Resumen de la Instalación"
    
    echo ""
    log_success "Configuración del sistema completada"
    echo ""
    echo "  Configuraciones aplicadas:"
    echo "    • Firewall: deshabilitado"
    echo "    • SELinux: disabled (requiere reinicio)"
    echo "    • Límites del sistema: configurados"
    echo "    • PAM: configurado"
    echo "    • Hostname: $(hostname)"
    echo "    • Parámetros del kernel: aplicados"
    echo "    • Dependencias: instaladas"
    echo "    • PAM multilib: instalado y verificado"
    echo ""
    echo "  Archivos de respaldo: ${BACKUP_DIR}"
    echo "  Log de instalación: ${LOG_FILE}"
    echo ""
    
    log_warning "IMPORTANTE: Se requiere REINICIAR el sistema para aplicar:"
    echo "    • Cambios de SELinux"
    echo "    • Parámetros del kernel"
    echo "    • Configuración de límites"
    echo ""
    
    if [[ ${INSTALL_ONLY} -eq 0 ]]; then
        echo "  Para ejecutar el instalador de IIS después del reinicio:"
        echo "    sudo ${SCRIPT_NAME} --install-only /ruta/al/instalador"
        echo ""
    fi
}

# ============================================================================
# FUNCIÓN PRINCIPAL
# ============================================================================

show_usage() {
    cat <<EOF
Uso: ${SCRIPT_NAME} [OPCIONES]

Instalador automatizado para IBM InfoSphere Information Server v11.7.1.6

OPCIONES:
    --install-only PATH    Solo ejecutar el instalador IIS (sin configuración)
    -h, --help            Mostrar esta ayuda
    -v, --version         Mostrar versión del script

EJEMPLOS:
    # Configuración completa del sistema
    sudo ${SCRIPT_NAME}
    
    # Solo ejecutar instalador (después de configurar)
    sudo ${SCRIPT_NAME} --install-only /opt/iis/setup

NOTAS:
    • Este script debe ejecutarse como root o con sudo
    • Se recomienda ejecutar en un sistema limpio
    • Los cambios requieren reinicio del sistema
    • Se crean respaldos automáticos de archivos modificados

Para más información, consulta el README.md

EOF
}

show_version() {
    echo "${SCRIPT_NAME} versión ${SCRIPT_VERSION}"
}

parse_arguments() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --install-only)
                INSTALL_ONLY=1
                if [[ -z "${2:-}" ]] || [[ "$2" == -* ]]; then
                    log_error "La opción --install-only requiere una ruta"
                    exit 1
                fi
                INSTALLER_PATH="$2"
                shift 2
                ;;
            -h|--help)
                show_usage
                exit 0
                ;;
            -v|--version)
                show_version
                exit 0
                ;;
            *)
                log_error "Opción desconocida: $1"
                show_usage
                exit 1
                ;;
        esac
    done
}

main() {
    # Crear directorio de logs
    mkdir -p "${LOG_DIR}"
    
    # Banner
    print_header "IBM InfoSphere Information Server - Instalador Automatizado v${SCRIPT_VERSION}"
    
    # Verificar permisos
    check_root
    
    # Parsear argumentos
    parse_arguments "$@"
    
    # Detectar sistema
    detect_system
    
    if [[ ${INSTALL_ONLY} -eq 1 ]]; then
        # Solo ejecutar instalador
        run_iis_installer
    else
        # Configuración completa
        configure_firewall_selinux
        configure_system_limits
        configure_pam
        configure_network
        configure_kernel_parameters
        ensure_dns
        configure_dnf
        configure_repositories
        install_dependencies
        handle_openssl_fips
        install_pam_multilib
        
        # Resumen
        print_summary
    fi
    
    log_success "Proceso completado exitosamente"
}

# ============================================================================
# PUNTO DE ENTRADA
# ============================================================================

# Manejo de errores
trap 'log_error "Error en línea $LINENO: comando '\''$BASH_COMMAND'\'' falló con código $?"; exit 1' ERR

# Ejecutar función principal
main "$@"
