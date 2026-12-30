# Tour de contrôle : envoie l’état d’une conversation Claude Code
# Auteur : Tom Rougeaud. Réalisé avec l’aide de l’IA : Claude Sonnet 5.6. Licence CC BY-NC 4.0.
# Le script n’affiche rien et n’arrête jamais Claude, même en cas d’erreur.
try {
    $dossier = $PSScriptRoot
    $config = Get-Content (Join-Path $dossier "config.json") -Raw -Encoding UTF8 | ConvertFrom-Json
    # Lit l’évènement transmis par Claude Code (texte UTF-8)
    $flux = New-Object IO.StreamReader([Console]::OpenStandardInput(), [Text.Encoding]::UTF8)
    $e = $flux.ReadToEnd() | ConvertFrom-Json

    # Nettoie un texte et le coupe à la longueur voulue
    function Raccourcir([string]$texte, [int]$n) {
        $t = ($texte -replace '[#*`>|_]', '' -replace '\s+', ' ').Trim()
        if ($t.Length -gt $n) { $t = $t.Substring(0, $n - 1) + [string][char]0x2026 }
        return $t
    }

    $etat = switch ($e.hook_event_name) {
        "UserPromptSubmit"  { "reflexion" }
        "PostToolUse"       { "reflexion" }
        "PreToolUse"        { "autorisation" }
        "PermissionRequest" { "autorisation" }
        "Notification"      { "autorisation" }
        "Stop"              { "reponse" }
        default             { $null }
    }
    if (-not $etat) { exit 0 }

    # Le nom de la conversation : les premiers mots de la première demande
    $id = ([string]$e.session_id) -replace '[^A-Za-z0-9-]', ''
    $fichierTitre = Join-Path $dossier "titre-$id.txt"
    if ($e.hook_event_name -eq "UserPromptSubmit" -and -not (Test-Path $fichierTitre)) {
        Set-Content $fichierTitre (Raccourcir $e.prompt 60) -Encoding UTF8
    }
    $titre = if (Test-Path $fichierTitre) { [string](Get-Content $fichierTitre -Raw -Encoding UTF8) } else { "Conversation" }
    $synthese = if ($etat -eq "reponse") { Raccourcir $e.last_assistant_message 140 } else { "" }

    $corps = @{ session_id = $id; etat = $etat; titre = $titre.Trim(); synthese = $synthese; appareil = "PC" } | ConvertTo-Json -Compress
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    Invoke-RestMethod -Method Post -Uri "https://$($config.projet).supabase.co/functions/v1/tdc" `
        -Headers @{ "x-tdc-code" = $config.ecriture } -ContentType "application/json; charset=utf-8" `
        -Body ([Text.Encoding]::UTF8.GetBytes($corps)) -TimeoutSec 8 | Out-Null
} catch { }
exit 0
