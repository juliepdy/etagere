# Étagère

Une étagère flottante pour glisser-déposer des fichiers sur Mac. Gratuite et open source, dans l'esprit de Dropover.

**Secoue la souris pendant que tu fais glisser un fichier** : une petite étagère apparaît à côté du curseur. Dépose-y tes fichiers, va où tu veux (autre dossier, autre appli, autre Space), puis fais glisser la pile pour tout déposer d'un coup.

## Fonctionnalités

- Secouer la souris pendant un glisser-déposer ouvre une étagère
- **⌥⇧D** (Option + Maj + D) ouvre une étagère à tout moment
- Accepte les fichiers, mais aussi les images et le texte venant d'un navigateur
- Miniatures empilées, avec le nombre d'éléments
- Faire glisser la pile dépose tous les fichiers. Une fois vidée, l'étagère se ferme toute seule
- Clic droit : afficher dans le Finder, ouvrir, copier, retirer le dernier élément, vider
- Vit dans la barre des menus, sans icône dans le Dock
- Option « Lancer au démarrage »

## Installation (le plus simple)

1. Télécharge **Etagere.zip** depuis la page [Releases](../../releases/latest)
2. Double-clique sur le zip, puis glisse **Etagere.app** dans ton dossier **Applications**
3. Ouvre-la. L'appli n'est pas signée par Apple, donc macOS va la bloquer la première fois :
   - ouvre **Réglages Système → Confidentialité et sécurité**
   - descends jusqu'au message à propos d'« Etagere », puis clique sur **Ouvrir quand même**
4. Une icône de plateau apparaît en haut à droite de l'écran : c'est prêt !

> Si macOS dit que l'appli est « endommagée », lance cette commande une fois dans le Terminal :
> ```bash
> xattr -dr com.apple.quarantine /Applications/Etagere.app
> ```

## Compiler soi-même

Il faut les outils de développement d'Apple (gratuits, pas besoin de Xcode) :

```bash
xcode-select --install
git clone https://github.com/juliepdy/etagere.git
cd etagere
./build.sh
```

`./build.sh` compile l'appli, l'installe dans `~/Applications` et la lance. `./build.sh --zip` crée `dist/Etagere.zip`, à partager.

Compatible macOS 13 et plus récent, sur Mac Apple Silicon et Intel. Tout le code est dans [`main.swift`](main.swift).

## Licence

MIT : fais-en ce que tu veux.
