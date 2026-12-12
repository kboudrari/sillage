# Sillage

Play Spotify on a Bluetooth speaker while your browser plays through your Mac speakers. Sillage is a native per-app audio router for macOS. The current app interface is in French.

[Website and interactive demo](https://kboudrari.github.io/sillage/) · [Site en français](https://kboudrari.github.io/sillage/fr/) · [Download for Apple Silicon](https://github.com/kboudrari/sillage/releases/tag/v0.1.0)

Sillage est une application macOS qui associe chaque application audio à une sortie connectée. Elle mémorise les choix sur ce Mac. Le paquet fourni est compilé pour Apple Silicon et nécessite macOS 14.2 ou plus récent.

## Écouter Spotify sur une enceinte et une vidéo sur le Mac

1. Connectez l’enceinte Bluetooth au Mac. Dans Spotify, sélectionnez « Cet ordinateur » si Spotify Connect diffuse déjà vers un autre appareil.
2. Ouvrez Sillage et lancez un morceau dans Spotify ainsi qu’une vidéo dans le navigateur.
3. Sur la ligne Spotify, choisissez l’enceinte. Lorsque macOS le demande, autorisez Sillage à enregistrer l’audio du système. Sillage utilise cette autorisation pour transférer le son en mémoire.
4. Sur la ligne du navigateur, choisissez les haut-parleurs intégrés. Si le Mac les utilise déjà par défaut, « Sortie du système » convient aussi.
5. Mettez en pause chaque source à tour de rôle pour vérifier la séparation.

Le menu « Sortie du système » libère le routage de l’application concernée. Fermer la fenêtre laisse le moteur en marche. Un clic sur l’icône du Dock rouvre la fenêtre. Quitter Sillage avec ⌘Q libère toutes les sorties.

Une enceinte déconnectée entraîne la libération de la capture. L’application source reprend alors son comportement audio habituel. Sillage réapplique le choix mémorisé lorsque la sortie redevient disponible.

## Si une source est absente ou silencieuse

- Lancez la lecture pour que macOS crée le processus audio. « Afficher toutes les apps » permet aussi de préparer le choix avant la lecture.
- Les onglets qui partagent le processus audio du navigateur utilisent la même sortie. Certains navigateurs délèguent l’audio à un service distinct. Si macOS ne permet pas de l’associer au navigateur, cherchez la ligne du service en lecture. Un service partagé regroupe les sources qu’il dessert.
- Si la sortie sélectionnée reste silencieuse, revenez à « Sortie du système ». Dans Réglages Système → Confidentialité et sécurité, vérifiez l’autorisation d’enregistrement audio du système de Sillage, puis relancez Sillage et sélectionnez à nouveau la sortie. Les contenus protégés peuvent restreindre la capture.

## Compiler

Depuis le dossier du projet, avec Swift 5.10 ou plus récent et un SDK macOS 14.2 ou plus récent, lancez la commande suivante.

```sh
./build.sh
```

Le script crée `build/Sillage.app` pour l’architecture du Mac et applique une signature locale. Ouvrez `Package.swift` dans Xcode pour modifier le code. Pour un essai avec l’autorisation audio de macOS, utilisez le paquet produit par le script, qui contient la description de confidentialité.

## Moteur audio

L’interface SwiftUI recense les clients de Core Audio et leurs sorties. Chaque route utilise un tap stéréo privé limité aux processus de l’application. Le mode `mutedWhenTapped` évite la duplication sur la sortie d’origine. Un périphérique agrégé privé lit le tap. Une unité de sortie HAL envoie les échantillons au périphérique choisi. Lorsque la source utilise déjà cette sortie, Sillage la laisse jouer directement.

Un tampon circulaire par route découple les horloges de capture et de lecture. Le lecteur adapte la fréquence et convertit la stéréo en mono pour les sorties à un canal. Les callbacks traitent les échantillons en mémoire. Les préférences contiennent uniquement les associations entre les applications et les périphériques.

La création des taps et l’autorisation requise sont décrites dans la [documentation Core Audio d’Apple](https://developer.apple.com/documentation/coreaudio/capturing-system-audio-with-core-audio-taps).

## Tester le traitement des échantillons

```sh
mkdir -p build
clang++ -std=c++17 -fsanitize=undefined Tests/AudioBridgeTests/StereoPipeTests.cpp -o build/test-audio
./build/test-audio
```

Ce test alimente deux routes avec des signaux synthétiques et vérifie leur isolation, la conversion stéréo/mono, la fréquence d’un signal rééchantillonné, le passage en silence et la reprise après saturation du tampon. La procédure d’écoute ci-dessus complète ce test sur les périphériques physiques.
