# Tour de contrôle : installation sur le PC (ajouter -Retirer pour tout enlever)
# Auteur : Tom Rougeaud. Réalisé avec l’aide de l’IA : Claude Sonnet 5.6. Licence CC BY-NC 4.0.
param([switch]$Retirer)
$ErrorActionPreference = "Stop"
$claude = Join-Path $env:USERPROFILE ".claude"
$dossier = Join-Path $claude "tdc"
$reglages = Join-Path $claude "settings.json"
New-Item -ItemType Directory -Force $dossier | Out-Null

# Fabrique un code au hasard, sans les caractères ambigus O 0 I 1 L
function NouveauCode([int]$n) {
    $alphabet = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"
    $alea = [Security.Cryptography.RandomNumberGenerator]::Create()
    $octet = New-Object byte[] 1
    $code = ""
    while ($code.Length -lt $n) {
        $alea.GetBytes($octet)
        if ($octet[0] -lt 248) { $code += $alphabet[$octet[0] % 31] }
    }
    return $code
}

# Lit les réglages de Claude Code et en garde une copie de secours
if (Test-Path $reglages) {
    Copy-Item $reglages "$reglages.sauvegarde-$(Get-Date -Format yyyyMMdd-HHmmss)"
    $r = Get-Content $reglages -Raw -Encoding UTF8 | ConvertFrom-Json
} else { $r = New-Object psobject }
if (-not $r) { $r = New-Object psobject }
if (-not $r.PSObject.Properties["hooks"]) { $r | Add-Member hooks (New-Object psobject) }

$script = (Join-Path $dossier "tdc-hook.ps1") -replace '\\', '/'
$evenements = [ordered]@{ UserPromptSubmit = ""; PreToolUse = "AskUserQuestion"; PermissionRequest = ""; Notification = "permission_prompt|elicitation_dialog"; PostToolUse = ""; Stop = "" }

foreach ($nom in $evenements.Keys) {
    # Garde les réglages existants et remplace seulement ceux de la tour de contrôle
    $anciens = @()
    if ($r.hooks.PSObject.Properties[$nom]) { $anciens = @($r.hooks.$nom | Where-Object { ($_ | ConvertTo-Json -Depth 10) -notmatch "tdc-hook" }) }
    if (-not $Retirer) {
        $action = [ordered]@{ type = "command"; command = "powershell.exe"; args = @("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", $script); timeout = 15 }
        if ($nom -eq "PostToolUse") { $action.async = $true }
        $groupe = [ordered]@{ hooks = @($action) }
        if ($evenements[$nom]) { $groupe.matcher = $evenements[$nom] }
        $anciens += $groupe
    }
    if ($r.hooks.PSObject.Properties[$nom]) { $r.hooks.PSObject.Properties.Remove($nom) }
    if ($anciens.Count -gt 0) { $r.hooks | Add-Member $nom @($anciens) }
}

if (-not $Retirer) {
    Copy-Item (Join-Path $PSScriptRoot "tdc-hook.ps1") $dossier -Force
    $fichier = Join-Path $dossier "config.json"
    if (Test-Path $fichier) { $config = Get-Content $fichier -Raw -Encoding UTF8 | ConvertFrom-Json }
    else {
        $projet = (Read-Host "Identifiant du projet Supabase (20 lettres)").Trim().ToLower()
        if ($projet -notmatch '^[a-z]{20}$') { throw "Identifiant incorrect : 20 lettres attendues." }
        $config = [pscustomobject]@{ projet = $projet; ecriture = (NouveauCode 32); lecture = (NouveauCode 10) }
        $config | ConvertTo-Json | Set-Content $fichier -Encoding UTF8
    }
}

# Écrit les réglages sans marque d’encodage (BOM)
[IO.File]::WriteAllText($reglages, ($r | ConvertTo-Json -Depth 20), (New-Object Text.UTF8Encoding($false)))

if ($Retirer) { Write-Host "Tour de contrôle retirée des réglages."; exit 0 }
Write-Host ""
Write-Host "Installation terminée." -ForegroundColor Green
Write-Host "1) Secret TDC_CODE_LECTURE, à saisir aussi sur l’iPad :"
Write-Host ("   " + $config.lecture.Substring(0,5) + "-" + $config.lecture.Substring(5,5)) -ForegroundColor Yellow
Write-Host "2) Secret TDC_CODE_ECRITURE : collez-le dans Supabase (il est copié)."
Set-Clipboard -Value $config.ecriture
Read-Host "Appuyez sur Entrée quand c’est fait" | Out-Null
Set-Clipboard -Value " "
