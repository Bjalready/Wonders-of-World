# ==============================================================================
# LANCEUR WORLDS OF WONDER - ACTION MAX (HYPSEUS SINGE)
# ==============================================================================

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# ------------------------------------------------------------------------------
# 1. CONFIGURATION DES CHEMINS
# ------------------------------------------------------------------------------
$BaseDir     = "E:\Emulators\WoW Action Max\WoW Action Max"
$HypseusExe  = Join-Path $BaseDir "hypseus.exe"
$HomeDir     = Join-Path $BaseDir "usr\share\games"
$GamesDir    = Join-Path $HomeDir "actionmax"
$XmlCatalog  = Join-Path $HomeDir "WoW Action Max.xml"
$CoversDir   = $GamesDir # À modifier si tes jaquettes sont dans un dossier 'screenshots'
$XpadderExe  = "E:\Emulators\Xpadder\Xpadder.exe"
$XpadderProf = Join-Path $BaseDir "ActionMax.xpadderprofile"

# ------------------------------------------------------------------------------
# 2. FONCTIONS MÉTIER & UTILITAIRES
# ------------------------------------------------------------------------------
function Write-Log {
    param([string]$Message, [string]$Level = "INFO")
    $Time = (Get-Date).ToString("HH:mm:ss")
    $LogBox.AppendText("[$Time] [$Level] $Message`r`n")
    $LogBox.ScrollToCaret()
}

function Update-CoverPreview {
    if ($PicCover.Image) {
        $PicCover.Image.Dispose()
        $PicCover.Image = $null
    }

    $Selected = $GameList.SelectedItem
    if (-not $Selected) { return }

    $Game = $script:GamesData[$Selected]
    if (-not $Game -or -not (Test-Path $CoversDir)) { return }

    $Keywords = @($Game.Name, $Game.RawName, $Game.Desc) | Where-Object { $_ } | ForEach-Object {
        ($_ -replace '[^a-zA-Z0-9]', '').ToLower()
    } | Select-Object -Unique

    $FoundCover = Get-ChildItem -Path $CoversDir -File | Where-Object {
        $_.Extension -match '^\.(png|jpg|jpeg|bmp)$'
    } | Where-Object {
        $CleanFile = ($_.BaseName -replace '[^a-zA-Z0-9]', '').ToLower()
        $Match = $false
        foreach ($Kw in $Keywords) {
            if ($CleanFile -like "*$Kw*") { $Match = $true; break }
        }
        $Match
    } | Select-Object -First 1

    if ($FoundCover) {
        $Stream = [System.IO.File]::OpenRead($FoundCover.FullName)
        try {
            $PicCover.Image = [System.Drawing.Image]::FromStream($Stream)
        }
        finally {
            $Stream.Close()
        }
    }
    else {
        Write-Log "Aucune image trouvée pour : $($Game.Desc)" "ALERTE"
    }
}

function Load-Catalog {
    $GameList.Items.Clear()
    $script:GamesData = @{}

    if (-not (Test-Path $XmlCatalog)) {
        Write-Log "Catalogue XML introuvable : $XmlCatalog" "ERREUR"
        return
    }

    try {
        [xml]$Xml = Get-Content -Path $XmlCatalog -Encoding UTF8
        $Count = 0

        foreach ($Game in $Xml.menu.game) {
            $RawName = $Game.name
            $Name = $RawName -replace '[^a-zA-Z0-9]', ''
            if ($Name -match 'ambush') { $Name = '38ambushalley' }
            if ($Name -match 'blue')   { $Name = 'bluethunder' }
            if ($Name -match 'hydro')  { $Name = 'hydrosub2021' }
            if ($Name -match 'pops')   { $Name = 'popsghostly' }
            if ($Name -match 'sonic')  { $Name = 'sonicfury' }

            $Desc = $Game.description
            $Year = $Game.year
            $FrameFile = Join-Path $GamesDir "$Name.txt"
            $SingeFile = Join-Path $GamesDir "$Name\$Name.singe"

            $Status = if ((Test-Path $SingeFile) -and (Test-Path $FrameFile)) { "[OK - SINGE]" } else { "[MANQUANT]" }
            $DisplayText = "{0,-35} ({1})  {2}" -f $Desc, $Year, $Status

            $GameList.Items.Add($DisplayText) | Out-Null
            $script:GamesData[$DisplayText] = @{
                Name      = $Name
                RawName   = $RawName
                Desc      = $Desc
                FramePath = $FrameFile
                SingePath = $SingeFile
            }
            $Count++
        }
        Write-Log "Catalogue chargé : $Count jeu(x) détecté(s)."
        if ($GameList.Items.Count -gt 0) {
            $GameList.SelectedIndex = 0
            Update-CoverPreview
        }
    }
    catch {
        Write-Log "Erreur de lecture du XML : $_" "ERREUR"
    }
}

function Sync-SingeEnvironment {
    # 1. Création de la jonction $BaseDir\singe -> $HomeDir
    $BinSingeLink = Join-Path $BaseDir "singe"
    $NeedJunction = $true
    if (Test-Path $BinSingeLink) {
        $LinkItem = Get-Item $BinSingeLink -Force
        if ($LinkItem.LinkType -eq "Junction" -and ($LinkItem.Target -contains $HomeDir)) {
            $NeedJunction = $false
        }
        else {
            cmd /c rmdir "`"$BinSingeLink`"" 2>$null
        }
    }
    if ($NeedJunction) {
        New-Item -ItemType Junction -Path $BinSingeLink -Target $HomeDir -Force | Out-Null
    }

    # 2. Rapatriement des sprites et sons égarés vers 'actionmax' (si CoversDir diffère)
    if ((Test-Path $CoversDir) -and ($CoversDir -ne $GamesDir)) {
        $MisplacedAssets = Get-ChildItem -Path $CoversDir -File | Where-Object {
            $_.Name -match '^sprite_' -or $_.Extension -match '^\.(wav|ogg|ttf)$'
        }
        foreach ($Asset in $MisplacedAssets) {
            $DestPath = Join-Path $GamesDir $Asset.Name
            Move-Item -Path $Asset.FullName -Destination $DestPath -Force
            Write-Log "Ressource déplacée vers actionmax : $($Asset.Name)"
        }
    }

    # 3. Correction des chemins dans tous les scripts (.singe et .lua)
    $AllScripts = Get-ChildItem -Path $GamesDir -Recurse -Include *.singe, *.lua -File
    foreach ($File in $AllScripts) {
        $Content = Get-Content -Path $File.FullName -Raw -Encoding UTF8
        $Updated = $Content -replace '\\', '/'
        $Updated = $Updated -replace '(?i)[a-z]:/[^"''\r\n]*?/usr/share/games/', ''
        $Updated = $Updated -replace '(?<!singe/)actionmax/', 'singe/actionmax/'
        if ($Updated -ne $Content) {
            Set-Content -Path $File.FullName -Value $Updated -Encoding UTF8 -NoNewline
        }
    }
}

function Launch-SelectedGame {
    if (-not (Test-Path $HypseusExe)) {
        Write-Log "Exécutable Hypseus introuvable : $HypseusExe" "ERREUR"
        return
    }

    $Selected = $GameList.SelectedItem
    if (-not $Selected) {
        Write-Log "Veuillez sélectionner un jeu dans la liste." "ALERTE"
        return
    }

    $Game = $script:GamesData[$Selected]
    if (-not (Test-Path $Game.SingePath)) {
        Write-Log "Fichier .singe introuvable : $($Game.SingePath)" "ERREUR"
        return
    }
    if (-not (Test-Path $Game.FramePath)) {
        Write-Log "Fichier framefile (.txt) introuvable : $($Game.FramePath)" "ERREUR"
        return
    }

    Sync-SingeEnvironment

    if ($ChkXpadder.Checked -and (Test-Path $XpadderExe) -and (Test-Path $XpadderProf)) {
        Start-Process -FilePath $XpadderExe -ArgumentList "`"$XpadderProf`" /M" -WindowStyle Hidden
        Write-Log "Profil Xpadder activé."
    }

    $ArgsList = @(
        "singe",
        "vldp",
        "-framefile", "`"$($Game.FramePath)`"",
        "-script", "`"$($Game.SingePath)`"",
        "-homedir", "`"$HomeDir`"",
        "-datadir", "`"$BaseDir`"",
        "-nohwaccel"
    )
    if ($ChkFullscreen.Checked) { $ArgsList += "-fullscreen" }

    Write-Log "Lancement : `"$HypseusExe`" $($ArgsList -join ' ')"

    $StdOutFile = Join-Path $env:TEMP "hypseus_stdout.txt"
    $StdErrFile = Join-Path $env:TEMP "hypseus_stderr.txt"
    if (Test-Path $StdOutFile) { Remove-Item $StdOutFile -Force }
    if (Test-Path $StdErrFile) { Remove-Item $StdErrFile -Force }

    try {
        $Process = Start-Process -FilePath $HypseusExe `
                                 -ArgumentList $ArgsList `
                                 -WorkingDirectory $BaseDir `
                                 -RedirectStandardOutput $StdOutFile `
                                 -RedirectStandardError $StdErrFile `
                                 -Wait -PassThru -NoNewWindow
        $ExitCode = $Process.ExitCode
        Write-Log "Jeu terminé (Code de sortie : $ExitCode)."

        if ($ExitCode -ne 0) {
            if (Test-Path $StdOutFile) {
                Get-Content $StdOutFile | Where-Object { $_.Trim() -ne "" } | ForEach-Object { Write-Log "[CONSOLE] $_" "ERREUR" }
            }
            if (Test-Path $StdErrFile) {
                Get-Content $StdErrFile | Where-Object { $_.Trim() -ne "" } | ForEach-Object { Write-Log "[STDERR] $_" "ERREUR" }
            }

            $PossibleLogs = @(
                (Join-Path $HomeDir "hypseus_log.txt"),
                (Join-Path $BaseDir "hypseus_log.txt"),
                (Join-Path $HomeDir "hypseus.log"),
                (Join-Path $BaseDir "hypseus.log")
            )

            $FoundLog = $PossibleLogs | Where-Object { Test-Path $_ } | Select-Object -First 1

            if ($FoundLog) {
                Write-Log "--- Contenu de : $FoundLog ---" "DIAGNOSTIC"
                Get-Content $FoundLog -Tail 25 | Where-Object { $_.Trim() -ne "" } | ForEach-Object { Write-Log $_ "HYPSEUS" }
            }
        }
    }
    catch {
        Write-Log "Impossible de démarrer Hypseus : $_" "ERREUR"
    }
}


# ------------------------------------------------------------------------------
# 3. INTERFACE GRAPHIQUE (WINFORMS)
# ------------------------------------------------------------------------------
$Form = New-Object System.Windows.Forms.Form
$Form.Text = "WoW Action Max"
$Form.Size = New-Object System.Drawing.Size(860, 580)
$Form.StartPosition = "CenterScreen"
$Form.BackColor = [System.Drawing.Color]::FromArgb(24, 24, 28)
$Form.ForeColor = [System.Drawing.Color]::White
$Form.FormBorderStyle = "FixedDialog"
$Form.MaximizeBox = $false

# Image Sinden Lightgun intégrée en Base64
$SindenBase64 = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAeCAYAAABqpJ3BAAABBklEQVR42mNgGG7Awz/m/2BiEwKMMEZmUdP/wR640/vqGNHFWGCM+3dvDckUw4IucOroHjjbzNoFzjezdhmUHmCit4XIAUQqe1B4ADkmSWUPCg9QOxYGxAPUjAUWfIYP5syL4YEHd28MyWKUEV9NTC2wY+MSRnw1/4O7NxgUlDWwyisqq2GtwEjOA6eO7sHITNjEiCn6aFaRYWtOkFpDwxx/6ugeuuQfJlJKDmwZHFemJ8XxN66cYcSVB+/fvYW3nUaTYpSeJRcLvZvoNC+FNHRMqGrZjStnGIlVq6Fj8p/U0oiFEgtHZGt0WHuAnNJoNAZGPUBhMhqNgVEPUJiMhnwMjIKBBgBYlaA/+cr2RQAAAABJRU5ErkJggg=="
$ImgBytes = [Convert]::FromBase64String($SindenBase64)
$MemStream = New-Object System.IO.MemoryStream(,$ImgBytes)
$Bmp = New-Object System.Drawing.Bitmap($MemStream)
$Form.Icon = [System.Drawing.Icon]::FromHandle($Bmp.GetHicon())

$PicLogo = New-Object System.Windows.Forms.PictureBox
$PicLogo.Location = New-Object System.Drawing.Point(20, 12)
$PicLogo.Size = New-Object System.Drawing.Size(48, 30)
$PicLogo.Image = $Bmp
$PicLogo.Add_Paint({
    param($sender, $e)
    $e.Graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
    $e.Graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::Half
    $e.Graphics.Clear($Form.BackColor)
    $e.Graphics.DrawImage($sender.Image, 0, 0, $sender.Width, $sender.Height)
})
$Form.Controls.Add($PicLogo)

# En-tête
$LblHeader = New-Object System.Windows.Forms.Label
$LblHeader.Text = "\\ Worlds of Wonder //"
$LblHeader.Font = New-Object System.Drawing.Font("Consolas", 16, [System.Drawing.FontStyle]::Bold)
$LblHeader.ForeColor = [System.Drawing.Color]::FromArgb(235, 130, 35)
$LblHeader.Location = New-Object System.Drawing.Point(76, 15)
$LblHeader.AutoSize = $true
$Form.Controls.Add($LblHeader)

# Sous-titre catalogue
$LblSub = New-Object System.Windows.Forms.Label
$LblSub.Text = "Catalogue des jeux disponibles :"
$LblSub.Font = New-Object System.Drawing.Font("Segoe UI", 9, [System.Drawing.FontStyle]::Bold)
$LblSub.Location = New-Object System.Drawing.Point(20, 55)
$LblSub.AutoSize = $true
$Form.Controls.Add($LblSub)

# Liste des jeux
$GameList = New-Object System.Windows.Forms.ListBox
$GameList.Location = New-Object System.Drawing.Point(20, 80)
$GameList.Size = New-Object System.Drawing.Size(530, 260)
$GameList.BackColor = [System.Drawing.Color]::FromArgb(15, 15, 18)
$GameList.ForeColor = [System.Drawing.Color]::LightGray
$GameList.Font = New-Object System.Drawing.Font("Consolas", 10)
$GameList.BorderStyle = "FixedSingle"
$GameList.Add_SelectedIndexChanged({ Update-CoverPreview })
$GameList.Add_DoubleClick({ Launch-SelectedGame })
$Form.Controls.Add($GameList)

# Bouton LANCER
$BtnLaunch = New-Object System.Windows.Forms.Button
$BtnLaunch.Text = "LANCER LE JEU"
$BtnLaunch.Location = New-Object System.Drawing.Point(570, 80)
$BtnLaunch.Size = New-Object System.Drawing.Size(250, 48)
$BtnLaunch.BackColor = [System.Drawing.Color]::FromArgb(230, 115, 25)
$BtnLaunch.ForeColor = [System.Drawing.Color]::White
$BtnLaunch.FlatStyle = "Flat"
$BtnLaunch.Font = New-Object System.Drawing.Font("Segoe UI", 10, [System.Drawing.FontStyle]::Bold)
$BtnLaunch.Add_Click({ Launch-SelectedGame })
$Form.Controls.Add($BtnLaunch)

# Bouton ACTUALISER
$BtnRefresh = New-Object System.Windows.Forms.Button
$BtnRefresh.Text = "Actualiser la liste"
$BtnRefresh.Location = New-Object System.Drawing.Point(570, 138)
$BtnRefresh.Size = New-Object System.Drawing.Size(250, 35)
$BtnRefresh.BackColor = [System.Drawing.Color]::FromArgb(45, 45, 52)
$BtnRefresh.FlatStyle = "Flat"
$BtnRefresh.Add_Click({ Load-Catalog })
$Form.Controls.Add($BtnRefresh)

# Cases à cocher
$ChkXpadder = New-Object System.Windows.Forms.CheckBox
$ChkXpadder.Text = "Activer profil Xpadder"
$ChkXpadder.Location = New-Object System.Drawing.Point(570, 185)
$ChkXpadder.AutoSize = $true
$Form.Controls.Add($ChkXpadder)

$ChkFullscreen = New-Object System.Windows.Forms.CheckBox
$ChkFullscreen.Text = "Mode Plein Écran"
$ChkFullscreen.Location = New-Object System.Drawing.Point(570, 210)
$ChkFullscreen.Checked = $true
$ChkFullscreen.AutoSize = $true
$Form.Controls.Add($ChkFullscreen)

# Aperçu de la pochette (Jaquette VHS)
$PicCover = New-Object System.Windows.Forms.PictureBox
$PicCover.Location = New-Object System.Drawing.Point(620, 240)
$PicCover.Size = New-Object System.Drawing.Size(150, 265)
$PicCover.BackColor = [System.Drawing.Color]::FromArgb(15, 15, 18)
$PicCover.BorderStyle = "FixedSingle"
$PicCover.SizeMode = "Zoom"
$Form.Controls.Add($PicCover)

# Journal d'exécution
$LblLog = New-Object System.Windows.Forms.Label
$LblLog.Text = "Journal d'exécution :"
$LblLog.Font = New-Object System.Drawing.Font("Segoe UI", 9, [System.Drawing.FontStyle]::Bold)
$LblLog.Location = New-Object System.Drawing.Point(20, 355)
$LblLog.AutoSize = $true
$Form.Controls.Add($LblLog)

$LogBox = New-Object System.Windows.Forms.TextBox
$LogBox.Location = New-Object System.Drawing.Point(20, 380)
$LogBox.Size = New-Object System.Drawing.Size(530, 145)
$LogBox.Multiline = $true
$LogBox.ReadOnly = $true
$LogBox.ScrollBars = "Vertical"
$LogBox.BackColor = [System.Drawing.Color]::FromArgb(12, 12, 14)
$LogBox.ForeColor = [System.Drawing.Color]::LightGray
$LogBox.Font = New-Object System.Drawing.Font("Consolas", 9)
$LogBox.BorderStyle = "FixedSingle"
$Form.Controls.Add($LogBox)

Write-Log "Émulateur : $HypseusExe"
Write-Log "Dossier pochettes : $CoversDir"
Load-Catalog
[void]$Form.ShowDialog()
