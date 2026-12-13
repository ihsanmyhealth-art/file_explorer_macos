# Koofr Hub macOS (Native Swift / SwiftUI)

Lightweight native macOS rewrite of Koofr Hub, preserving all multi-cloud, local explorer, photo/EXIF/map, staging, recycle bin, duplicate analyzer, and embedded/hosted print workflows without JVM/Kotlin overhead.

## Features Preserved
- **Multi-Cloud & Protocol Support**: Koofr, WebDAV, Google Drive, OneDrive, FTP, FTPS, SFTP
- **Finder-Style Dual/Detail File Explorer**: List & Grid views, breadcrumbs, pinned favorites, category filters, sorting, hidden files toggle, multi-select batch actions (Copy, Move, ZIP, Extract, Stage/Backup, Share, Delete)
- **Photo & Media Hub**: Timeline, Albums, MapKit GPS photo pins (Street / Satellite / Topo), Favorites, Cloud photos, and EXIF inspector
- **Tools & Staging**: Pending cloud edit sync queue, local staging folder, Recycle Bin with restore/purge, Storage Analyzer & SHA-256 duplicate finder, embedded WebKit Print Preprocessor (`print_tool.html`) & hosted print portal, Microsoft Web App & Gemini launch helpers
- **Keychain Security**: Credentials & OAuth tokens stored in macOS Keychain

## Build via SwiftPM / Xcode
```bash
swift build -c release
```
