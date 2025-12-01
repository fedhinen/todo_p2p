# Todo P2P

Aplicación de lista de tareas (Todo) con sincronización peer-to-peer (P2P) descentralizada usando Flutter. Permite que múltiples dispositivos en la misma red local sincronicen automáticamente sus tareas sin necesidad de un servidor central.

## 🏗️ Arquitectura

### Arquitectura General

```mermaid
flowchart TB
    subgraph UI["Flutter UI Layer"]
        Pages["TodoListPage, HomePage, OnboardingPage"]
    end
    
    subgraph Services["Service Layer"]
        TodoService["TodoService<br/>(CRUD Operaciones)"]
        SyncService["SyncService<br/>(Sincronización P2P)"]
        DiscoveryService["DeviceDiscoveryService<br/>(mDNS + Auth)"]
        BackgroundSync["BackgroundSyncService<br/>(Sync en background)"]
        
        TodoService --> BackgroundSync
        SyncService --> BackgroundSync
        DiscoveryService --> SyncService
    end
    
    subgraph Persistence["Persistence Layer"]
        subgraph DB["AppDatabase (Floor/SQLite)"]
            TodoItem["TodoItem"]
            OperationLog["OperationLog<br/>(CRDT)"]
            SyncMetadata["SyncMetadata<br/>(Vector Clocks)"]
        end
        
        SecureStorage["SecureStorage<br/>- Ed25519 Keys<br/>- Group ID"]
        SharedPrefs["SharedPreferences<br/>- Device ID<br/>- Config"]
    end
    
    UI --> Services
    Services --> Persistence
```

### Arquitectura de Sincronización P2P

```mermaid
sequenceDiagram
    participant A as Device A
    participant mDNS as mDNS/Bonjour<br/>(UDP 5354)
    participant B as Device B
    participant TCP as TCP Server<br/>(Port 8888)
    
    Note over A,B: 1. Device Discovery
    A->>mDNS: Broadcast service (_todop2p._tcp)
    B->>mDNS: Listen for services
    mDNS->>B: Device A discovered
    
    Note over A,B: 2. Authentication (Ed25519)
    B->>A: Handshake {deviceId, publicKey, groupId}
    A->>B: Challenge {random_bytes}
    B->>A: Response {signature}
    A->>A: Verify signature
    
    Note over A,B: 3. Synchronization
    B->>TCP: Connect to Device A
    B->>A: Send vector clock
    A->>B: Send vector clock
    
    Note over A,B: 4. Compare & Exchange
    A->>A: Compare vector clocks
    B->>B: Compare vector clocks
    A->>B: Send missing operations
    B->>A: Send missing operations
    
    Note over A,B: 5. Apply & Merge
    A->>A: Apply remote ops + Merge clocks
    B->>B: Apply remote ops + Merge clocks
```

### Flujo de Sincronización Detallado

```mermaid
flowchart TB
    Start([Iniciar Sync]) --> Discovery{¿Dispositivos<br/>descubiertos?}
    
    Discovery -->|No| Wait[Esperar descubrimiento]
    Wait --> Discovery
    
    Discovery -->|Sí| Auth{¿Autenticado?}
    Auth -->|No| DoAuth[Autenticar con Ed25519]
    DoAuth --> AuthResult{¿Éxito?}
    AuthResult -->|No| Skip[Omitir dispositivo]
    AuthResult -->|Sí| Connect
    
    Auth -->|Sí| Connect[Conectar TCP]
    
    Connect --> Exchange[Intercambiar Vector Clocks]
    Exchange --> Compare{Comparar<br/>Clocks}
    
    Compare -->|EQUAL| Done[Sincronizado]
    Compare -->|HAPPENS_BEFORE| Receive[Recibir ops remotas]
    Compare -->|HAPPENS_AFTER| Send[Enviar ops locales]
    Compare -->|CONCURRENT| BiSync[Sincronización bidireccional]
    
    Receive --> Apply[Aplicar operaciones]
    Send --> Apply
    BiSync --> Apply
    
    Apply --> Merge[Merge vector clocks]
    Merge --> Update[Actualizar syncedDevices]
    Update --> Done
    
    Done --> NextDevice{¿Más<br/>dispositivos?}
    NextDevice -->|Sí| Auth
    NextDevice -->|No| End([Fin])
    
    Skip --> NextDevice
```

### Modelo de Datos

#### **TodoItem** (Tareas)
```dart
{
  id: UUID,
  title: String,
  dueDate: int?,          // Unix timestamp (millis)
  isCompleted: bool,
  createdAt: int,         // Unix timestamp (millis)
  updatedAt: int          // Unix timestamp (millis)
}
```

#### **OperationLog** (Registro de operaciones CRDT)
```dart
{
  id: int (auto),
  operationType: String,   // 'insert', 'update', 'delete'
  tableName: String,       // 'todo_items'
  recordId: String,        // UUID del TodoItem
  oldData: String?,        // JSON del estado anterior
  newData: String?,        // JSON del estado nuevo
  vectorClock: String,     // JSON: {"device1": 5, "device2": 3}
  timestamp: int,          // Unix timestamp (millis)
  deviceId: String,
  syncedDevices: String    // JSON array: ["device1", "device2"]
}
```

#### **SyncMetadata** (Metadatos de sincronización)
```dart
{
  deviceId: String (PK),
  vectorClock: String,     // JSON del vector clock
  lastSync: int            // Unix timestamp (millis)
}
```

### Vector Clocks y CRDT

La aplicación utiliza **vector clocks** para resolver conflictos de manera determinista en un sistema P2P descentralizado:

```
Ejemplo de resolución de conflicto:

Device A: { "deviceA": 5, "deviceB": 3 }
Device B: { "deviceA": 4, "deviceB": 6 }

Comparación:
- A[deviceA]=5 > B[deviceA]=4  (A más reciente para deviceA)
- A[deviceB]=3 < B[deviceB]=6  (B más reciente para deviceB)

Resultado: CONCURRENT → usar timestamp para desempate
```

**Reglas de comparación:**
- `HAPPENS_BEFORE`: Todas las entradas de A ≤ B y al menos una <
- `HAPPENS_AFTER`: Todas las entradas de A ≥ B y al menos una >
- `CONCURRENT`: Ninguna de las anteriores → usar timestamp
- `EQUAL`: Todas las entradas son iguales

### Servicios Principales

#### **TodoService**
- CRUD de tareas (crear, leer, actualizar, eliminar)
- Registra cada operación en `OperationLog` con vector clock
- Actualiza vector clock local en cada modificación
- Gestiona timestamps y UUIDs

#### **SyncService**
- Sincronización bidireccional con dispositivos autenticados
- Compara vector clocks para determinar operaciones faltantes
- Aplica operaciones remotas localmente
- Merge de vector clocks después de sincronización
- Actualiza `syncedDevices` para evitar envíos duplicados

#### **DeviceDiscoveryService**
- Descubrimiento de dispositivos usando mDNS/Bonjour
- Broadcast multicast UDP para fallback
- Servidor TCP en puerto 8888 para sincronización
- Autenticación Ed25519 de dispositivos del mismo grupo
- Gestión de conexiones entrantes y salientes

#### **BackgroundSyncService**
- Sincronización automática periódica en segundo plano
- Usa `flutter_background_service` para Android/iOS
- Activo incluso con la app cerrada
- Sincroniza cada minuto cuando hay batería suficiente

## 🚀 Configuración para Desarrollo

### Prerrequisitos

- **Flutter SDK**: 3.9.2 o superior
- **Dart SDK**: 3.9.2 o superior
- **Android Studio** o **Xcode** (para iOS)
- **Dispositivos/Emuladores**: Al menos 2 para probar sincronización P2P

### Instalación

1. **Clonar el repositorio**
```bash
git clone <repository-url>
cd todo_p2p
```

2. **Instalar dependencias**
```bash
flutter pub get
```

3. **Generar código de Floor (base de datos)**
```bash
dart run build_runner build --delete-conflicting-outputs
```

Este comando genera:
- `lib/database/app_database.g.dart`
- DAOs con código generado

### Configuración de Desarrollo

#### Variables de Entorno

No requiere variables de entorno. La configuración se genera automáticamente en el primer arranque:

- **Device ID**: UUID único generado automáticamente
- **Claves Ed25519**: Par de claves pública/privada generadas en primer uso
- **Group ID**: Generado a partir de la frase mnemónica BIP39 (12 palabras)

#### Configuración de Red

Para pruebas en desarrollo, asegúrate de que:

1. **Dispositivos en la misma red local**: Conectados al mismo WiFi
2. **Firewall**: Permitir tráfico en puerto **8888 TCP** y **5354 UDP**
3. **mDNS habilitado**: En la mayoría de redes WiFi domésticas está habilitado por defecto

### Ejecutar la Aplicación

#### Desarrollo con Hot Reload

```bash
# Ejecutar en dispositivo/emulador conectado
flutter run

# Ejecutar en dispositivo específico
flutter devices
flutter run -d <device-id>

# Modo debug con logs detallados
flutter run --verbose
```

#### Probar Sincronización P2P

Para probar la sincronización, necesitas al menos 2 dispositivos:

**Opción 1: 2 Dispositivos Físicos**
```bash
# Terminal 1: Dispositivo Android 1
flutter run -d <device-1-id>

# Terminal 2: Dispositivo Android 2
flutter run -d <device-2-id>
```

**Opción 2: 1 Dispositivo Físico + 1 Emulador**
```bash
# Terminal 1: Emulador
flutter run -d emulator-5554

# Terminal 2: Dispositivo físico
flutter run -d <physical-device-id>
```

**Opción 3: Linux Desktop + Android**
```bash
# Terminal 1: Linux desktop
flutter run -d linux

# Terminal 2: Android
flutter run -d <android-device-id>
```

### Proceso de Onboarding

En el primer arranque:

1. **Generar frase mnemónica**: 12 palabras BIP39
2. **Guardar frase**: Usuario debe guardar en lugar seguro
3. **Generar claves**: Par Ed25519 derivado de la semilla
4. **Generar Group ID**: Hash del par de claves
5. **Asignar Device ID**: UUID único

**Para añadir más dispositivos al grupo:**
- Usar la misma frase mnemónica de 12 palabras
- Todos los dispositivos del grupo compartirán el mismo `Group ID`
- Solo dispositivos con el mismo `Group ID` pueden autenticarse

### Debugging

#### Ver logs en tiempo real

```bash
# Android
flutter logs

# Filtrar logs de sincronización
flutter logs | grep "🔄\|✅\|❌"
```

#### Inspeccionar base de datos SQLite

```bash
# Extraer base de datos del dispositivo
adb pull /data/data/com.example.todo_p2p/app_flutter/app_database.db

# Abrir con sqlite3
sqlite3 app_database.db

# Consultas útiles
SELECT * FROM todo_items;
SELECT * FROM operation_log ORDER BY timestamp DESC LIMIT 10;
SELECT * FROM sync_metadata;
```

#### Debug de descubrimiento de dispositivos

Usa el archivo `lib/debug_discovery.dart` para probar el descubrimiento:

```bash
flutter run lib/debug_discovery.dart
```

### Build para Producción

#### Android APK

```bash
# Build APK debug
flutter build apk --debug

# Build APK release
flutter build apk --release

# APK generado en: build/app/outputs/flutter-apk/app-release.apk
```

#### Android App Bundle (AAB)

```bash
flutter build appbundle --release

# AAB generado en: build/app/outputs/bundle/release/app-release.aab
```

#### iOS

```bash
# Requiere Xcode y certificados de desarrollo
flutter build ios --release
```

#### Linux Desktop

```bash
flutter build linux --release

# Ejecutable en: build/linux/x64/release/bundle/
```

### Testing

```bash
# Ejecutar todos los tests
flutter test

# Test con cobertura
flutter test --coverage

# Ver cobertura en HTML
genhtml coverage/lcov.info -o coverage/html
open coverage/html/index.html
```

## 📱 Plataformas Soportadas

- ✅ **Android** 6.0+ (API 23+)
- ✅ **iOS** 12.0+
- ✅ **Linux Desktop**
- ⚠️ **macOS** (requiere configuración adicional de permisos de red)
- ⚠️ **Windows** (requiere configuración de firewall)
- ❌ **Web** (no soporta mDNS/Bonjour ni TCP sockets)

## 🔐 Seguridad

### Criptografía

- **Ed25519**: Firma digital para autenticación de dispositivos
- **BIP39**: Generación de frases mnemónicas de 12 palabras
- **flutter_secure_storage**: Almacenamiento seguro de claves privadas

### Privacidad

- ✅ Sin servidor central - todos los datos permanecen en los dispositivos
- ✅ Sin telemetría ni analytics
- ✅ Sincronización solo con dispositivos del mismo grupo
- ✅ Autenticación criptográfica antes de cualquier sincronización

### Consideraciones

- Las claves privadas nunca se transmiten por la red
- La frase mnemónica debe guardarse de forma segura (no recuperable)
- La sincronización solo funciona en red local (no internet)

## 🛠️ Tecnologías Utilizadas

| Tecnología | Propósito |
|------------|-----------|
| **Flutter 3.24+** | Framework UI multiplataforma |
| **Floor 1.4** | ORM SQLite para Flutter |
| **Bonsoir 6.0** | mDNS/Bonjour para descubrimiento de dispositivos |
| **cryptography 2.7** | Ed25519, hashing criptográfico |
| **pointycastle 3.9** | Implementación alternativa de Ed25519 |
| **bip39_mnemonic 4.0** | Generación de frases mnemónicas |
| **flutter_secure_storage 9.0** | Almacenamiento seguro de credenciales |
| **flutter_background_service 5.1** | Sincronización en segundo plano |
| **uuid 4.3** | Generación de identificadores únicos |
| **shared_preferences 2.2** | Almacenamiento de preferencias |

## 📝 Estructura del Proyecto

```
lib/
├── main.dart                          # Entry point de la aplicación
├── debug_discovery.dart               # Utilidad de debug para descubrimiento
├── database/
│   ├── app_database.dart              # Configuración Floor
│   ├── app_database.g.dart            # [Generado] Implementación Floor
│   ├── dao/
│   │   ├── operation_log_dao.dart
│   │   ├── sync_metadata_dao.dart
│   │   └── todo_item_dao.dart
│   └── entities/
│       ├── operation_log.dart         # Modelo CRDT
│       ├── sync_metadata.dart
│       └── todo_item.dart
├── models/
│   └── device_info.dart               # Información de dispositivos P2P
├── pages/
│   ├── home.dart                      # Página principal (lista de grupos)
│   ├── onboarding.dart                # Setup inicial (frase mnemónica)
│   └── todo_list_page.dart            # Lista de tareas
├── services/
│   ├── background_sync_service.dart   # Sincronización en background
│   ├── device_discovery_service.dart  # Descubrimiento y autenticación
│   ├── sync_service.dart              # Lógica de sincronización P2P
│   └── todo_service.dart              # CRUD de tareas
└── utils/
    ├── preferences.dart               # SharedPreferences wrapper
    └── secure_storage.dart            # Secure storage wrapper
```

## 🐛 Troubleshooting

### Dispositivos no se descubren

1. **Verificar conectividad**: Ambos dispositivos en la misma red WiFi
2. **Firewall**: Deshabilitar temporalmente o permitir puertos 8888, 5354
3. **Permisos Android**: Verificar permisos de red local en configuración
4. **Logs**: Buscar mensajes de error en `flutter logs`

### Sincronización no funciona

1. **Autenticación**: Verificar que ambos dispositivos usan la misma frase mnemónica
2. **Group ID**: Comparar en logs que ambos tienen el mismo `Group ID`
3. **Vector Clocks**: Verificar en base de datos que se actualizan correctamente
4. **Conexión TCP**: Verificar que puerto 8888 está accesible

### Errores de compilación

```bash
# Limpiar y regenerar
flutter clean
flutter pub get
dart run build_runner build --delete-conflicting-outputs
```