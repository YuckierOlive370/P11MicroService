# Practica 11 — Orquestación de Microservicios
# Guía para Windows 11

## Requisitos previos

Instala esto antes de empezar:

1. **Docker Desktop** → https://www.docker.com/products/docker-desktop/
2. **Git Bash** (viene con Git for Windows) → https://git-scm.com/download/win
   - Úsalo como tu terminal principal para todos los comandos de esta práctica
3. **OpenSSH para Windows** — viene incluido en Windows 11, solo actívalo:
   - Inicio → Configuración → Aplicaciones → Características opcionales
   - Busca "Cliente OpenSSH" → Instalar (si no aparece ya instalado)

> Todos los comandos de esta guía se ejecutan en **Git Bash**, no en CMD ni PowerShell.

---

## Estructura del proyecto

```
practica11/
├── docker-compose.yml
├── .env
├── README.md
├── nginx/
│   ├── nginx.conf
│   └── conf.d/
│       └── default.conf
├── app/
│   ├── index.html
│   └── health.html
└── postgres/
    └── init/
        └── 01_init.sql
```

## Arquitectura de redes

```
Tu navegador (Windows)
       │
       ▼
[NGINX :80] ── red_publica ── [webapp]    <- sin puerto al host
                                
[postgres] ── red_datos ────── [pgadmin]  <- sin puertos al host
(internal: true — bloqueada del exterior)
```

---

## Despliegue

Abre **Git Bash**, navega a la carpeta del proyecto y ejecuta:

```bash
# Levantar todo el stack
docker-compose up -d

# Ver estado de los contenedores
docker-compose ps

# Ver logs en tiempo real (Ctrl+C para salir)
docker-compose logs -f
```

Verifica que el sitio carga abriendo en tu navegador:
```
http://localhost
```

---

## Pruebas de aceptación

---

### Prueba 11.1 — Validación de aislamiento de red

**Objetivo:** demostrar que postgres y pgadmin no son accesibles desde fuera de Docker.

En Git Bash, intenta conectarte a los puertos internos directamente:

```bash
# Intento a postgres (debe fallar)
curl http://localhost:5432

# Intento a pgadmin (debe fallar)
curl http://localhost:5050
```

**Resultado esperado:**
- `curl: (7) Failed to connect to localhost port 5432` OK
- `curl: (7) Failed to connect to localhost port 5050` OK

Esto demuestra que los servicios son invisibles fuera de Docker porque
no tienen `ports:` definidos en el docker-compose.yml.

> Captura de pantalla: muestra la terminal con los dos errores de conexion.

---

### Prueba 11.2 — Validación de resolución interna DNS

**Objetivo:** demostrar que los contenedores se encuentran por nombre de servicio.

```bash
# Entrar al contenedor de pgadmin y hacer ping a postgres por nombre
docker exec practica11_pgadmin ping -c 4 postgres
```

Si ping no esta disponible en pgadmin, usa esta alternativa:

```bash
# Alternativa con nslookup
docker exec practica11_pgadmin nslookup postgres
```

**Resultado esperado:**
- La IP interna de postgres se resuelve correctamente por nombre OK
- No se usan IPs fijas, solo el nombre del servicio definido en el compose OK

> Captura de pantalla: muestra la respuesta con la IP resuelta del contenedor postgres.

---

### Prueba 11.3 — Túnel SSH cifrado hacia pgAdmin

Esta prueba tiene dos partes: activar SSH en Windows y crear el tunel.

#### Parte A — Activar el servidor SSH en Windows 11

Abre **PowerShell como Administrador** y ejecuta:

```powershell
# Instalar el servidor OpenSSH (si no esta instalado)
Add-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0

# Iniciar el servicio SSH
Start-Service sshd

# Configurar para que inicie automaticamente
Set-Service -Name sshd -StartupType Automatic
```

Verifica que SSH esta corriendo:

```powershell
Get-Service sshd
```

Debe mostrar `Status: Running`.

Obtén tu IP local:

```powershell
ipconfig
```

Anota la IP de tu adaptador (ej: 192.168.1.X).

#### Parte B — Bloquear puertos con el Firewall de Windows

En **PowerShell como Administrador**:

```powershell
# Bloquear acceso externo al puerto de pgadmin
New-NetFirewallRule -DisplayName "Bloquear pgAdmin directo" `
  -Direction Inbound -Protocol TCP -LocalPort 5050 `
  -Action Block

# Bloquear acceso externo a postgres
New-NetFirewallRule -DisplayName "Bloquear PostgreSQL directo" `
  -Direction Inbound -Protocol TCP -LocalPort 5432 `
  -Action Block
```

#### Parte C — Crear el túnel SSH

En **Git Bash** (deja esta ventana abierta mientras usas el tunel):

```bash
#========Crear llaves para SSH========

# 1. Generar par de llaves (sin passphrase)
ssh-keygen -t ed25519 -f "$env:USERPROFILE\.ssh\id_practica11" -N ""

# 2. Autorizar la llave pública para tu usuario administrador
$pubkey   = Get-Content "$env:USERPROFILE\.ssh\id_practica11.pub"
$authfile = "$env:ProgramData\ssh\administrators_authorized_keys"

# Recrear el archivo limpio
Remove-Item $authfile -ErrorAction SilentlyContinue
New-Item $authfile -ItemType File -Force
Set-Content $authfile $pubkey

# 3. Dar permisos correctos (usa el nombre real del grupo en tu idioma)
icacls $authfile /inheritance:r
icacls $authfile /grant "NT AUTHORITY\SYSTEM:(F)"
icacls $authfile /grant "BUILTIN\Administradores:(F)"   # En Windows en español

# 4. Reiniciar el servicio SSH
Restart-Service sshd

# 5. Probar conexión
ssh -i "$env:USERPROFILE\.ssh\id_practica11" -o StrictHostKeyChecking=no cesar@localhost echo "FUNCIONA"

#========Crear llaves para SSH FIN========

# Tunel SSH hacia pgadmin
# Formato: ssh -L PUERTO_LOCAL:NOMBRE_CONTENEDOR:PUERTO usuario@IP
ssh -i "$env:USERPROFILE\.ssh\id_practica11" -L 8080:127.0.0.1:5050 cesar@localhost
```

Reemplaza TU_USUARIO_WINDOWS con tu nombre de usuario de Windows
(el mismo con el que inicias sesion).

Mientras el tunel este activo, abre en tu navegador:

```
http://localhost:8080
```

**Resultado esperado:** El panel pgAdmin carga correctamente OK

Credenciales de acceso:
- Email:    admin@practica11.local
- Password: PgAdmin_S3guro!

Para conectar pgAdmin a la base de datos dentro del panel:
- Host:     postgres
- Port:     5432
- Database: practica11_db
- User:     admin_practica
- Password: P@ssw0rd_Seguro123

> Capturas de pantalla necesarias:
> 1. El tunel SSH activo en la terminal
> 2. El navegador mostrando pgAdmin en localhost:8080

---

### Prueba 11.4 — Persistencia y healthcheck

**Objetivo:** verificar que los datos sobreviven a un docker-compose down y que
pgAdmin espera el healthcheck de postgres antes de arrancar.

#### Paso 1 — Verificar datos iniciales

```bash
docker exec practica11_postgres psql -U admin_practica -d practica11_db \
  -c "SELECT * FROM registros_practica;"
```

#### Paso 2 — Destruir todo el stack (sin borrar volúmenes)

```bash
docker-compose down
```

#### Paso 3 — Volver a levantar

```bash
docker-compose up -d
```

#### Paso 4 — Verificar orden de arranque (healthcheck)

```bash
docker-compose logs --tail=30 pgadmin
```

Busca en los logs una linea similar a:
```
practica11_pgadmin  | pgAdmin 4 - Application Initialisation
```
Esto debe aparecer solo despues de que postgres reporte healthy.

Para ver el estado en tiempo real en Git Bash:

```bash
# Equivalente a watch en Windows
while true; do docker-compose ps; sleep 3; clear; done
```

#### Paso 5 — Confirmar que los datos persisten

```bash
docker exec practica11_postgres psql -U admin_practica -d practica11_db \
  -c "SELECT * FROM registros_practica;"
```

**Resultado esperado:**
- Los 3 registros iniciales siguen presentes OK
- pgAdmin arranco despues de que postgres estuviera healthy OK

> Capturas de pantalla:
> 1. docker-compose ps mostrando los healthchecks
> 2. La consulta SQL con los datos intactos

---

## Comandos útiles adicionales

```bash
# Ver el estado de los healthchecks
docker inspect --format="{{.Name}} -> {{.State.Health.Status}}" \
  practica11_postgres practica11_pgadmin practica11_pgadmin

# Inspeccionar las redes creadas
docker network ls | grep practica11

# Ver que contenedores pertenecen a red_datos
docker network inspect practica11_red_datos

# Detener sin borrar volumenes
docker-compose down

# Detener Y borrar volumenes (borra todos los datos)
docker-compose down -v
```
#   P 1 1 M i c r o S e r v i c e  
 