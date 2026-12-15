# reMarkable Exporter (macOS)

Une application macOS native (**Swift / SwiftUI**) simple et grand public pour exporter vos cahiers, PDF annotés et dossiers depuis une tablette **reMarkable** vers votre Mac en **PDF**, sans terminal, sans mot de passe SSH et sans Developer Mode.

---

## Pourquoi cette approche ?

L'application utilise l'**interface web USB** intégrée à la tablette (`http://10.11.99.1`) :

- **Zéro friction** : aucune configuration SSH, aucun mot de passe root, aucune réinitialisation.
- **Rendu PDF natif** : la tablette convertit elle-même vos annotations (`.rm`) en PDF propre à la volée.
- **Native macOS** : application légère (< 1 Mo), fluide, avec sélecteur de dossier Finder natif (`NSOpenPanel`).
- **Robuste** : export séquentiel pour ne pas saturer la tablette, gestion des doublons, et reprise possible si la tablette se met en veille pendant un gros transfert.

---

## Fonctionnalités

- **Détection automatique** de la tablette toutes les 2 secondes dès qu'elle est branchée en USB-C.
- **Explorateur arborescent** fidèle à la tablette avec cases à cocher **tri-état** sur les dossiers, recherche instantanée et compteur de sélection.
- **Gestion des doublons** au choix :
  - `Renommer (fichier (2).pdf)`
  - `Ignorer les fichiers existants`
  - `Remplacer les fichiers existants`
- **Reprise sur mise en veille** : si la tablette coupe la connexion USB pendant l'export, l'app conserve la liste des fichiers restants et propose de reprendre en un clic.
- **Mode démo intégré** (sans tablette) : accessible depuis l'écran d'accueil ou via `Cmd + Shift + D` pour tester l'interface et générer de vrais PDF d'exemple.

---

## Utilisation (utilisateur final)

1. Ouvrez **`dist/reMarkable Exporter.app`** *(au premier lancement sans signature Apple Developer, faites **Clic droit > Ouvrir**)*.
2. Branchez votre tablette reMarkable au Mac avec un câble **USB-C**.
3. Sur la tablette, activez **Réglages > Stockage > Interface web USB** (*USB web interface*).
4. Sélectionnez les dossiers ou documents souhaités puis cliquez sur **Exporter vers le Mac…**.

> **Astuce :** gardez l'écran de la tablette allumé pendant un gros export (l'interface web USB se coupe lorsque la tablette passe en veille).

---

## Compiler et empaqueter le `.app`

### Prérequis
- macOS **13.0** (Ventura) ou plus récent
- Xcode ou Apple Command Line Tools (`swift` 5.9+)

### Générer `dist/reMarkable Exporter.app`

```bash
chmod +x scripts/build_app.sh
./scripts/build_app.sh
```

Le script :
1. Compile le binaire en mode `release`.
2. Crée le bundle `dist/reMarkable Exporter.app`.
3. Génère l'icône `AppIcon.icns` et copie `Resources/Info.plist` (incluant l'exception ATS pour `http://10.11.99.1`).
4. Applique une signature ad-hoc (`codesign --force --deep --sign -`).

---

## Architecture du projet

```text
reMarkable/
├── Package.swift
├── Resources/
│   └── Info.plist                        # Configuration bundle + exception ATS (10.11.99.1)
├── scripts/
│   └── build_app.sh                      # Build Release + icône + packaging .app
├── Sources/RemarkableExporter/
│   ├── App/
│   │   └── RemarkableExporterApp.swift   # Point d'entrée SwiftUI & menus
│   ├── Models/
│   │   ├── RMItem.swift                  # Modèle JSON API reMarkable (VissibleName, Type, etc.)
│   │   └── RMNode.swift                  # Nœud d'arborescence (dossiers / documents)
│   ├── Services/
│   │   ├── RemarkableAPI.swift           # Client HTTP URLSession (ping rapide + download 120s)
│   │   ├── DemoRemarkableClient.swift    # Client simulé hors-ligne pour le mode démo
│   │   ├── DeviceMonitor.swift           # Polling automatique de connexion (2s)
│   │   ├── TreeBuilder.swift             # Reconstruction récursive de l'arborescence
│   │   └── ExportManager.swift           # Export séquentiel, sanitisation, conflits, reprise
│   ├── ViewModels/
│   │   └── MainViewModel.swift           # État global MVVM, sélection tri-état, progression
│   └── Views/
│       ├── ContentView.swift             # Routage des écrans
│       ├── OnboardingView.swift          # Écran d'accueil guidé (état déconnecté)
│       ├── BrowserView.swift             # Arborescence, recherche et sélection
│       └── ExportProgressView.swift      # Progression, pause/reprise et récapitulatif
└── Tests/RemarkableExporterTests/
    └── RemarkableExporterTests.swift     # Tests unitaires (décodage, arbre, conflits, reprise)
```

---

## Endpoints API utilisés

L'application communique exclusivement en local avec la tablette via :

| Action | Méthode & URL | Description |
| :--- | :--- | :--- |
| Lister la racine | `POST http://10.11.99.1/documents/` | Retourne la liste JSON des dossiers/documents à la racine |
| Lister un dossier | `POST http://10.11.99.1/documents/<ID>` | Retourne le contenu JSON d'un dossier (`CollectionType`) |
| Exporter un PDF | `GET http://10.11.99.1/download/<ID>/placeholder` | Génère et télécharge le PDF annoté |

---

## Distribution grand public (optionnel)

Pour distribuer l'application à d'autres utilisateurs sans avertissement Gatekeeper :
1. Compilez en Universal Binary (`arm64` + `x86_64`) via Xcode.
2. Signez avec un certificat **Developer ID Application** (compte Apple Developer requis).
3. Notarisez avec `xcrun notarytool submit` puis `xcrun stapler staple`.
4. Empaquetez dans une image disque `.dmg` (ex. avec `create-dmg`).
