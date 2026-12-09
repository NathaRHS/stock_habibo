# Remet l'application dans l'etat de demonstration (donnees simulees du 07/10 au 07/12/2026) :
#   1. la base MySQL, a partir de la sauvegarde ;
#   2. les bons et les photos des articles, dans Backend\uploads.
#
# Arretez le backend, puis lancez :
#   powershell -ExecutionPolicy Bypass -File demo\restaurer.ps1
param(
    [string]$Base = "stock_habibo",
    [string]$Sauvegarde = "D:\DOSSIER_STAGE\sauvegardes\stock_habibo_demo.sql",
    [switch]$Oui
)

$ErrorActionPreference = "Stop"
$projet = Split-Path $PSScriptRoot -Parent
$mysql = "C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe"
$proprietes = Join-Path $projet "Backend\src\main\resources\application.properties"
$uploads = Join-Path $projet "Backend\uploads"

foreach ($chemin in $mysql, $Sauvegarde, $proprietes) {
    if (-not (Test-Path $chemin)) { throw "Introuvable : $chemin" }
}

if (-not $Oui) {
    Write-Host "La base '$Base' va etre remplacee. Tout ce qui a ete fait depuis la sauvegarde sera perdu."
    if ((Read-Host "Tapez OUI pour continuer") -cne "OUI") { Write-Host "Annule."; exit 1 }
}

# Le mot de passe est lu dans la configuration du backend, jamais ecrit ici.
$ligne = Select-String -Path $proprietes -Pattern "^spring\.datasource\.password=(.*)$" | Select-Object -First 1
$env:MYSQL_PWD = $ligne.Matches[0].Groups[1].Value.Trim()
$connexion = "-h", "127.0.0.1", "-P", "3307", "-u", "root", "--default-character-set=utf8mb4"

try {
    & $mysql @connexion -e "CREATE DATABASE IF NOT EXISTS $Base CHARACTER SET utf8mb4"
    if ($LASTEXITCODE -ne 0) { throw "MySQL est-il demarre sur le port 3307 ?" }

    & $mysql @connexion $Base -e ("source " + $Sauvegarde.Replace("\", "/"))
    if ($LASTEXITCODE -ne 0) { throw "La restauration de la base a echoue." }

    New-Item -ItemType Directory -Force $uploads | Out-Null
    Copy-Item (Join-Path $PSScriptRoot "bons\*") $uploads -Force
    Copy-Item (Join-Path $PSScriptRoot "photos\*") $uploads -Force
}
finally {
    Remove-Item Env:MYSQL_PWD -ErrorAction SilentlyContinue
}

Write-Host "Termine. Relancez le backend, puis reconnectez-vous sur le web et le mobile."
