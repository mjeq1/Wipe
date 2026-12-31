<div align="center">

<sub>Click a language to open it. The other language closes.<br>Haz clic en un idioma para abrirlo. El otro idioma se cierra.</sub>

</div>

<details name="lang" open>
<summary><strong>Español</strong></summary>

<div align="center">

<img src="https://raw.githubusercontent.com/mjeq1/Wipe/main/assets/icon.png" alt="Wipe icon" width="140" />

# Wipe

### Borra los datos de una app en iOS

App independiente para iOS que limpia los elementos del Keychain, las claves del iCloud key-value store y los archivos locales de una app. Solo limpieza, sin tweaks.

<br/>

[![Latest release](https://img.shields.io/github/v/release/mjeq1/Wipe?style=for-the-badge&labelColor=0d1117&color=fa2f47)](https://github.com/mjeq1/Wipe/releases)
[![License](https://img.shields.io/github/license/mjeq1/Wipe?style=for-the-badge&labelColor=0d1117&color=fa2f47)](https://github.com/mjeq1/Wipe/blob/main/LICENSE)
[![Platform](https://img.shields.io/badge/iOS-arm64e-3ddc84?style=for-the-badge&labelColor=0d1117)](https://developer.apple.com/ios/)
[![Build](https://img.shields.io/github/actions/workflow/status/mjeq1/Wipe/build.yml?style=for-the-badge&labelColor=0d1117)](https://github.com/mjeq1/Wipe/actions)

<br/>

</div>

---

## Descripción

**Wipe** es una app independiente para iOS que borra los datos de otra app: elementos del Keychain, claves del iCloud key-value store y archivos locales. Funciona sin tweaks ni jailbreak avanzado. Solo limpieza.

> [!IMPORTANT]
> Usa el proyecto bajo tu propia responsabilidad. Borrar datos puede provocar pérdida de información de la app objetivo.

---

## Características

- Limpieza de elementos del Keychain de una app.
- Borrado de claves del iCloud key-value store.
- Eliminación de archivos locales de la app.
- Sin tweaks ni inyección permanente.
- IPA sin firma para arm64e, generada en GitHub Actions.

---

## Descarga

La última versión está en la página de **[Releases](https://github.com/mjeq1/Wipe/releases)**.

| Archivo | Dispositivo |
| --- | --- |
| `Wipe.ipa` | iOS arm64e sin firma |

> Instálala con tu método preferido (Sideloadly, AltStore, etc.).

---

## Compilar desde el código fuente

### Requisitos

- GitHub Actions (runner `xcode-27`).
- Bundle id: `com.example.wipe`.

### Pasos

1. Haz push a `main` o ejecuta el workflow manualmente.
2. Descarga la IPA sin firma del release `latest`.

---

## Estructura del proyecto

```
.
├── jinsb/            # Código inyectado (motor)
├── tools/            # Scripts auxiliares
├── assets/           # Icono de la app
├── build.sh          # Script de build
└── .github/workflows # Workflow de GitHub Actions
```

---

## Tecnología

- Objective-C
- GitHub Actions (xcode-27)
- Motor jinsb (fijado en commit específico)

---

## Contribuir

Las contribuciones son bienvenidas. Abre un issue para reportar errores o proponer mejoras, y envía un pull request con cambios pequeños y enfocados.

---

## Licencia

Este proyecto se distribuye bajo la **GNU General Public License v3.0 (GPLv3)**. Consulta el archivo [LICENSE](LICENSE) para más detalles.

---

<div align="center">

Hecho con ❤️ para iOS,  
Jeremias Quintiero. ;)

</div>

</details>

<details name="lang">
<summary><strong>English</strong></summary>

<div align="center">

<img src="https://raw.githubusercontent.com/mjeq1/Wipe/main/assets/icon.png" alt="Wipe icon" width="140" />

# Wipe

### Wipe an app's data on iOS

Standalone iOS app that wipes an app's Keychain items, iCloud key-value keys and local files. Wipe-only, no tweaks.

<br/>

[![Latest release](https://img.shields.io/github/v/release/mjeq1/Wipe?style=for-the-badge&labelColor=0d1117&color=fa2f47)](https://github.com/mjeq1/Wipe/releases)
[![License](https://img.shields.io/github/license/mjeq1/Wipe?style=for-the-badge&labelColor=0d1117&color=fa2f47)](https://github.com/mjeq1/Wipe/blob/main/LICENSE)
[![Platform](https://img.shields.io/badge/iOS-arm64e-3ddc84?style=for-the-badge&labelColor=0d1117)](https://developer.apple.com/ios/)
[![Build](https://img.shields.io/github/actions/workflow/status/mjeq1/Wipe/build.yml?style=for-the-badge&labelColor=0d1117)](https://github.com/mjeq1/Wipe/actions)

<br/>

</div>

---

## Description

**Wipe** is a standalone iOS app that wipes another app's data: Keychain items, iCloud key-value keys and local files. It works without tweaks or permanent injection. Wipe-only.

> [!IMPORTANT]
> Use the project at your own risk. Wiping data can cause data loss in the target app.

---

## Features

- Wipes an app's Keychain items.
- Deletes iCloud key-value keys.
- Removes the app's local files.
- No tweaks or permanent injection.
- Unsigned arm64e IPA built on GitHub Actions.

---

## Download

The latest version is on the **[Releases](https://github.com/mjeq1/Wipe/releases)** page.

| File | Device |
| --- | --- |
| `Wipe.ipa` | Unsigned iOS arm64e |

> Install it with your preferred method (Sideloadly, AltStore, etc.).

---

## Build from source

### Requirements

- GitHub Actions (runner `xcode-27`).
- Bundle id: `com.example.wipe`.

### Steps

1. Push to `main` or run the workflow manually.
2. Download the unsigned IPA from the `latest` release.

---

## Project structure

```
.
├── jinsb/            # Injected code (engine)
├── tools/            # Helper scripts
├── assets/           # App icon
├── build.sh          # Build script
└── .github/workflows # GitHub Actions workflow
```

---

## Technology

- Objective-C
- GitHub Actions (xcode-27)
- jinsb engine (pinned to a specific commit)

---

## Contributing

Contributions are welcome. Open an issue to report bugs or suggest improvements, and send a pull request with small, focused changes.

---

## License

This project is distributed under the **GNU General Public License v3.0 (GPLv3)**. See the [LICENSE](LICENSE) file for details.

---

<div align="center">

Made with ❤️ for iOS,  
Jeremias Quintiero. ;)

</div>

</details>
