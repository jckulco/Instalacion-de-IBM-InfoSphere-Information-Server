# IBM InfoSphere Information Server - Instalador Automatizado para RHEL

[![License](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![RHEL](https://img.shields.io/badge/RHEL-9.x-red.svg)](https://www.redhat.com/en/technologies/linux-platforms/enterprise-linux)
[![Version](https://img.shields.io/badge/version-2.0.0-green.svg)](https://github.com)

Script automatizado para preparar e instalar **IBM InfoSphere Information Server v11.7.1.6** en sistemas basados en Red Hat Enterprise Linux 9.x.

## 📋 Tabla de Contenidos

- [Características](#-características)
- [Sistemas Soportados](#-sistemas-soportados)
- [Requisitos Previos](#-requisitos-previos)
- [Instalación](#-instalación)
- [Uso](#-uso)
- [Qué Hace el Script](#-qué-hace-el-script)
- [Estructura del Proyecto](#-estructura-del-proyecto)
- [Ejemplos](#-ejemplos)
- [Solución de Problemas](#-solución-de-problemas)
- [Notas Importantes](#-notas-importantes)
- [Contribuir](#-contribuir)
- [Licencia](#-licencia)

## ✨ Características

- **Configuración Completa del Sistema**: Prepara automáticamente el sistema operativo con todos los requisitos de IIS
- **Gestión Inteligente de Repositorios**: Detecta suscripción RHEL y configura fallback automático a CentOS Stream
- **Instalación de Dependencias**: Instala todas las librerías y paquetes necesarios, incluyendo PAM multilib
- **Logging Detallado**: Registro completo de todas las operaciones en `/var/log/iis-installer/`
- **Respaldos Automáticos**: Crea copias de seguridad de todos los archivos modificados
- **Validaciones Robustas**: Verifica requisitos del sistema y valida cada paso
- **Modo Solo-Instalador**: Opción para ejecutar únicamente el instalador de IIS
- **Manejo de Errores**: Detección y reporte detallado de errores con códigos de salida apropiados

## 🖥️ Sistemas Soportados

| Sistema Operativo | Versión | Estado |
|-------------------|---------|--------|
| Red Hat Enterprise Linux | 9.x | ✅ Soportado |
| Rocky Linux | 9.x | ✅ Soportado |
| AlmaLinux | 9.x | ✅ Soportado |
| CentOS Stream | 9 | ✅ Soportado |

**Arquitectura**: x86_64 (64-bit)

## 📦 Requisitos Previos

### Hardware Mínimo

- **CPU**: 4 cores (recomendado 8+)
- **RAM**: 16 GB (recomendado 32 GB+)
- **Disco**: 100 GB libres (recomendado 200 GB+)
- **Red**: Conexión a Internet para descargar paquetes

### Software

- Sistema operativo RHEL 9.x o compatible recién instalado
- Acceso root o sudo
- Conexión a Internet activa
- (Opcional) Suscripción activa de Red Hat

### Antes de Ejecutar

1. **Respaldo del Sistema**: Realiza un snapshot o respaldo completo
2. **Planificación de Red**: Ten listos hostname e IP del servidor
3. **Información de RAM**: Conoce la cantidad de RAM física del servidor
4. **Instalador de IIS**: Descarga el instalador de IBM InfoSphere Information Server v11.7.1.6

## 🚀 Instalación

### Descarga del Script

```bash
# Clonar el repositorio
git clone https://github.com/tu-usuario/iis-rhel-installer.git
cd iis-rhel-installer

# O descargar directamente
curl -O https://raw.githubusercontent.com/tu-usuario/iis-rhel-installer/main/install_iis_rhel.sh
chmod +x install_iis_rhel.sh
```

### Verificación del Script

```bash
# Verificar la versión
./install_iis_rhel.sh --version

# Ver ayuda
./install_iis_rhel.sh --help
```

## 📖 Uso

### Modo 1: Configuración Completa (Recomendado)

Este modo configura completamente el sistema y lo prepara para la instalación de IIS:

```bash
sudo ./install_iis_rhel.sh
```

**El script solicitará:**
- Hostname completo del servidor (ej: `srv-iis-01.dominio.local`)
- Cantidad de RAM en GB (ej: `32`)

**Después de completar, REINICIA el sistema:**

```bash
sudo reboot
```

### Modo 2: Solo Ejecutar Instalador

Después de reiniciar, ejecuta el instalador de IIS con entorno limpio:

```bash
sudo ./install_iis_rhel.sh --install-only /ruta/al/instalador/setup
```

### Opciones de Línea de Comandos

```bash
# Mostrar ayuda
./install_iis_rhel.sh --help

# Mostrar versión
./install_iis_rhel.sh --version

# Ejecutar solo instalador
./install_iis_rhel.sh --install-only /opt/iis/setup
```

## 🔧 Qué Hace el Script

### 1. Configuración de Seguridad

- ✅ Deshabilita y detiene `firewalld`
- ✅ Configura SELinux en modo `disabled`
- ✅ Actualiza `/etc/pam.d/other` con configuración estándar

### 2. Configuración del Sistema

- ✅ Establece límites del sistema en `/etc/security/limits.conf`:
  - `nofile`: 10240 (archivos abiertos)
  - `nproc`: unlimited (procesos)
- ✅ Configura hostname del servidor
- ✅ Actualiza `/etc/hosts` con IP y hostname

### 3. Parámetros del Kernel

Configura `/etc/sysctl.conf` basado en la RAM del servidor:

```bash
kernel.msgmax=65536
kernel.msgmnb=65536
kernel.msgmni=<1024 * RAM_GB>
kernel.randomize_va_space=0
kernel.sem=250 256000 32 <256 * RAM_GB>
kernel.shmall=4294967296
kernel.shmmax=<RAM_GB en bytes>
kernel.shmmni=<256 * RAM_GB>
```

### 4. Gestión de Repositorios

**Con Suscripción RHEL:**
- Habilita repositorio `codeready-builder`
- Usa repositorios oficiales de Red Hat

**Sin Suscripción RHEL:**
- Configura automáticamente repositorios de CentOS Stream 9
- Deshabilita plugin `subscription-manager`
- Configura repos: BaseOS, AppStream, CRB

### 5. Instalación de Dependencias

Instala paquetes esenciales:

```
glibc, libXp, libXau, libXext, libX11, libxcb, libXmu, libXtst
libnsl, elfutils, gcc, gcc-c++, libgcc, libstdc++, libaio
nss-softokn-freebl, perl-Net-Ping, bc, lsof, net-tools
ed, unzip, chkconfig, ksh
```

### 6. PAM Multilib

- ✅ Instala `pam` (64-bit) y `pam.i686` (32-bit)
- ✅ Verifica `libpam.so.0` en ambas arquitecturas
- ✅ Actualiza caché del enlazador dinámico

### 7. Ejecución del Instalador

Ejecuta el instalador de IIS con:
- Entorno limpio (sin variables heredadas)
- `umask 022`
- `IBM_JAVA_OPTIONS=""` (vacío)
- PATH mínimo y controlado

## 📁 Estructura del Proyecto

```
iis-rhel-installer/
├── install_iis_rhel.sh          # Script principal unificado
├── README.md                     # Este archivo
├── LICENSE                       # Licencia del proyecto
└── .bob/                         # Directorio de configuración Bob Shell
    └── .bob-errors/              # Logs de errores
        └── errors-2026-07-14.log
```

### Archivos Generados Durante la Ejecución

```
/var/log/iis-installer/
└── install-YYYYMMDD-HHMMSS.log   # Log detallado de la instalación

/root/iis-backups-YYYYMMDD-HHMMSS/
├── selinux.config.bak.*          # Respaldo de configuración SELinux
├── limits.conf.bak.*             # Respaldo de límites del sistema
├── other.bak.*                   # Respaldo de PAM
├── hosts.bak.*                   # Respaldo de /etc/hosts
└── sysctl.conf.bak.*             # Respaldo de parámetros del kernel
```

## 💡 Ejemplos

### Ejemplo 1: Instalación Completa en RHEL 9.3 con Suscripción

```bash
# 1. Descargar y preparar el script
sudo curl -O https://raw.githubusercontent.com/tu-usuario/iis-rhel-installer/main/install_iis_rhel.sh
sudo chmod +x install_iis_rhel.sh

# 2. Ejecutar configuración completa
sudo ./install_iis_rhel.sh

# Durante la ejecución, proporcionar:
# - Hostname: srv-iis-prod-01.empresa.local
# - RAM: 64

# 3. Reiniciar el sistema
sudo reboot

# 4. Después del reinicio, ejecutar instalador
sudo ./install_iis_rhel.sh --install-only /opt/IBM/IIS/setup
```

### Ejemplo 2: Instalación en Rocky Linux 9 sin Suscripción

```bash
# El script detectará automáticamente la falta de suscripción
# y configurará repositorios de CentOS Stream

sudo ./install_iis_rhel.sh

# El script mostrará:
# ⚠ Sin suscripción RHEL activa. Configurando repositorios CentOS Stream...
# ✓ Repositorios CentOS Stream configurados

# Continuar normalmente con hostname y RAM
```

### Ejemplo 3: Solo Ejecutar Instalador (Sistema Ya Configurado)

```bash
# Si el sistema ya fue configurado previamente
sudo ./install_iis_rhel.sh --install-only /mnt/iis-installer/setup

# El instalador se ejecutará con entorno limpio
```

## 🔍 Solución de Problemas

### Error: "Sin suscripción RHEL activa"

**Síntoma**: El script indica que no hay suscripción activa

**Solución**: 
- El script configurará automáticamente repositorios de CentOS Stream
- Alternativamente, registra tu sistema RHEL:
  ```bash
  sudo subscription-manager register
  sudo subscription-manager attach --auto
  ```

### Error: "No se pudo instalar PAM multilib"

**Síntoma**: Falla la instalación de `pam.i686`

**Solución**:
```bash
# Limpiar caché de DNF
sudo dnf clean all
sudo rm -rf /var/cache/dnf/*

# Intentar instalación manual
sudo dnf install -y pam pam.i686 --allowerasing
```

### Error: "DNS no resuelve correctamente"

**Síntoma**: El script no puede descargar paquetes

**Solución**:
```bash
# El script configurará automáticamente DNS públicos
# O configurar manualmente:
echo "nameserver 8.8.8.8" | sudo tee /etc/resolv.conf
echo "nameserver 1.1.1.1" | sudo tee -a /etc/resolv.conf
```

### Verificar Logs

```bash
# Ver log más reciente
sudo tail -f /var/log/iis-installer/install-*.log

# Buscar errores
sudo grep -i error /var/log/iis-installer/install-*.log

# Ver todo el log
sudo less /var/log/iis-installer/install-*.log
```

### Restaurar Configuración Original

```bash
# Los respaldos están en:
ls -la /root/iis-backups-*/

# Restaurar un archivo específico
sudo cp /root/iis-backups-*/sysctl.conf.bak.* /etc/sysctl.conf
```

## ⚠️ Notas Importantes

### Reinicio Obligatorio

**IMPORTANTE**: Después de ejecutar la configuración completa, **DEBES REINICIAR** el sistema para que los cambios surtan efecto:

- Cambios de SELinux
- Parámetros del kernel
- Límites del sistema

### Compatibilidad con Versiones de IIS

Este script está optimizado para **IBM InfoSphere Information Server v11.7.1.6**. Para otras versiones:

- Verifica los requisitos específicos en la documentación de IBM
- Ajusta los parámetros del kernel si es necesario
- Consulta las dependencias requeridas

### Entorno de Producción

Para entornos de producción:

1. **Prueba primero** en un entorno de desarrollo/QA
2. **Documenta** los valores específicos (hostname, RAM, etc.)
3. **Planifica** una ventana de mantenimiento para el reinicio
4. **Verifica** los respaldos antes de proceder
5. **Revisa** los logs después de la instalación

### Seguridad

- El script deshabilita `firewalld` y `SELinux` según requisitos de IIS
- En producción, considera configurar reglas de firewall específicas después de la instalación
- Revisa las políticas de seguridad de tu organización

### Soporte de Red Hat

**IMPORTANTE**: El uso de repositorios de CentOS Stream en sistemas RHEL **NO está soportado por Red Hat**. Esta funcionalidad está diseñada para:

- Entornos de laboratorio
- Pruebas y desarrollo
- Demostraciones

Para producción, se recomienda usar una suscripción válida de Red Hat.

## 🤝 Contribuir

Las contribuciones son bienvenidas. Por favor:

1. Fork el repositorio
2. Crea una rama para tu feature (`git checkout -b feature/AmazingFeature`)
3. Commit tus cambios (`git commit -m 'Add some AmazingFeature'`)
4. Push a la rama (`git push origin feature/AmazingFeature`)
5. Abre un Pull Request

### Reportar Problemas

Si encuentras un bug o tienes una sugerencia:

1. Verifica que no exista un issue similar
2. Crea un nuevo issue con:
   - Descripción detallada del problema
   - Pasos para reproducir
   - Sistema operativo y versión
   - Logs relevantes

## 📄 Licencia

Este proyecto está licenciado bajo la Licencia MIT - ver el archivo [LICENSE](LICENSE) para más detalles.

## 📞 Contacto

- **Proyecto**: IBM InfoSphere Information Server - Instalador Automatizado
- **Repositorio**: [GitHub](https://github.com/tu-usuario/iis-rhel-installer)
- **Issues**: [GitHub Issues](https://github.com/tu-usuario/iis-rhel-installer/issues)

## 🙏 Agradecimientos

- IBM por InfoSphere Information Server
- Comunidad de Red Hat Enterprise Linux
- Comunidad de CentOS Stream
- Todos los contribuidores del proyecto

---

**Nota**: Este es un proyecto de automatización no oficial. IBM InfoSphere Information Server es una marca registrada de IBM Corporation.

## 📚 Referencias

- [IBM InfoSphere Information Server Documentation](https://www.ibm.com/docs/en/iis)
- [Red Hat Enterprise Linux 9 Documentation](https://access.redhat.com/documentation/en-us/red_hat_enterprise_linux/9)
- [CentOS Stream Documentation](https://docs.centos.org/en-US/stream/)

## 🔄 Historial de Versiones

### v2.0.0 (2026-07-14)
- ✨ Script unificado con todas las funcionalidades
- ✨ Mejoras en manejo de errores y logging
- ✨ Validaciones robustas de prerequisitos
- ✨ Soporte para múltiples distribuciones RHEL-based
- ✨ Gestión inteligente de repositorios
- ✨ Respaldos automáticos de configuraciones

### v1.x (Versiones Anteriores)
- Scripts separados para cada funcionalidad
- Configuración manual de repositorios
- Logging básico

---

**¿Preguntas o problemas?** Abre un [issue](https://github.com/tu-usuario/iis-rhel-installer/issues) en GitHub.