1. Configuration des chemins et dépendances

Au tout début, le script charge les bibliothèques graphiques Windows (System.Windows.Forms et System.Drawing) nécessaires pour dessiner la fenêtre, les boutons et les images.
Il définit ensuite l'arborescence de ton émulateur :
• $BaseDir / $HypseusExe : Le dossier racine et l'exécutable d'Hypseus Singe.
• $HomeDir / $GamesDir : Le répertoire de travail (usr\share\games) et le sous-dossier actionmax où se trouvent les vidéos, les scripts .singe et les framefiles .txt.
• $XmlCatalog : Le fichier XML (format HyperSpin/LaunchBox) qui sert de base de données pour lister les jeux.
• $CoversDir : Le dossier scanné pour afficher les jaquettes VHS (actuellement identique à $GamesDir).
• $XpadderExe / $XpadderProf : L'outil de mappage manette/pistolet et le profil dédié à l'Action Max.

2. Les fonctions principales


Write-Log (Journalisation en temps réel)

Ajoute chaque événement horodaté ([HH:mm:ss] [NIVEAU] Message) dans la zone de texte en bas de l'interface et fait défiler automatiquement vers la dernière ligne.

Load-Catalog (Lecture du catalogue XML)

1. Vide la liste actuelle et lit le fichier WoW Action Max.xml.
2. Normalisation des noms : Nettoie le nom brut ($RawName) et force la correspondance avec les 5 noms de dossiers officiels de la ludothèque Action Max (38ambushalley, bluethunder, hydrosub2021, popsghostly, sonicfury).
3. Vérification des fichiers : Contrôle la présence du fichier vidéo (<nom>.txt) et du script de jeu (<nom>\<nom>.singe) pour afficher [OK - SINGE] ou [MANQUANT] à côté de l'année de sortie.
4. Stocke les chemins complets dans un dictionnaire en mémoire ($script:GamesData) pour un accès instantané lors du clic.

Update-CoverPreview (Aperçu des jaquettes)

À chaque changement de sélection dans la liste, cette fonction libère l'image précédente de la mémoire (Dispose()), puis cherche dans $CoversDir un fichier image (.png, .jpg, .jpeg, .bmp) dont le nom correspond au jeu sélectionné. Elle ouvre l'image via un flux mémoire (FileStream fermé aussitôt) afin d'éviter de verrouiller le fichier image sur Windows.

Sync-SingeEnvironment (Préparation automatique avant lancement)

C'est le moteur de réparation automatique du script qui évite les erreurs classiques d'Hypseus Singe :
1. Jonction symbolique (mklink /J) : Hypseus cherche souvent les scripts dans un sous-dossier singe à côté de hypseus.exe. Le script crée ou répare automatiquement une jonction virtuelle reliant $BaseDir\singe vers $HomeDir.
2. Rapatriement des ressources : Si $CoversDir est différent de $GamesDir, il déplace automatiquement les fichiers sprite_*, .wav, .ogg ou .ttf égarés vers le dossier actionmax.
3. Correction des chemins internes (Regex) : Parcourt tous les fichiers .singe et .lua pour remplacer les antislashs Windows (\) par des slashs Unix (/), supprimer les chemins absolus codés en dur (ex: C:/.../usr/share/games/) et uniformiser les appels vers singe/actionmax/.

Launch-SelectedGame (Exécution et diagnostic)

1. Vérifie que hypseus.exe, le fichier .singe et le framefile .txt existent bien.
2. Lance Sync-SingeEnvironment.
3. Si la case Xpadder est cochée, démarre Xpadder en arrière-plan (/M pour minimisé) avec le profil ActionMax.xpadderprofile.
4. Construit la ligne de commande Hypseus (singe vldp -framefile ... -script ... -homedir ... -datadir ... -nohwaccel, plus -fullscreen si coché).
5. Lance l'émulateur en mode bloquant (-Wait) tout en redirigeant les sorties console (stdout et stderr) vers des fichiers temporaires.
6. Diagnostic en cas de crash : Si Hypseus se ferme avec un code d'erreur différent de 0, le script récupère les messages d'erreur console ainsi que les 25 dernières lignes du fichier hypseus_log.txt pour les afficher directement dans ton journal.

3. L'interface graphique (WinForms)

• En-tête & Icône : Décode une chaîne Base64 intégrée directement dans le script pour générer le logo et l'icône de fenêtre du pistolet Sinden Lightgun (avec rendu NearestNeighbor pour garder les pixels nets sans flou).
• Interactions : Permet de lancer un jeu soit par un double-clic dans la liste, soit via le bouton orange LANCER LE JEU.
• Libération mémoire (ajout optionnel) : Les objets GDI+ (Bitmap, Icon, Image) n'étant pas toujours nettoyés immédiatement par PowerShell à la fermeture, l'événement FormClosing permet de libérer proprement la RAM.
