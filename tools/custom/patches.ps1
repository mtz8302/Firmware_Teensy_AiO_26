<#
tools/custom/patches.ps1 - Patch-Serie des Kapitels steer_handmode erzeugen

Siehe knowledge/CUSTOM_STEER_HANDMODE.md, Abschnitt 3 (Notfallweg ohne Git-Historie).

Erzeugt custom/patches/NNNN-*.patch = alle Custom-Commits auf der Basis.
Wieder-Einbau auf einem fremden/frischen Upstream-Stand:
    git am custom/patches/*.patch

Beispiel:
  powershell -File tools/custom/patches.ps1
  powershell -File tools/custom/patches.ps1 -BaseTag base/pr63-cff8947 -OutDir custom/patches
#>
param(
    [string]$BaseTag = 'base/pr63-cff8947',
    [string]$OutDir  = 'custom/patches'
)

$ErrorActionPreference = 'Stop'
$repo = (& git rev-parse --show-toplevel 2>$null)
if ($LASTEXITCODE -ne 0 -or -not $repo) { Write-Host 'Abbruch: kein Git-Repository'; exit 1 }
Push-Location $repo
try {
    & git rev-parse --verify --quiet "refs/tags/$BaseTag" *> $null
    if ($LASTEXITCODE -ne 0) { Write-Host "Abbruch: Basis-Tag '$BaseTag' fehlt"; exit 1 }

    $n = (& git rev-list --count "$BaseTag..HEAD")
    Write-Host ("Custom-Commits auf {0}: {1}" -f $BaseTag, $n)
    if ($n -eq 0) { Write-Host 'Nichts zu exportieren.'; exit 0 }

    if (Test-Path -LiteralPath $OutDir) {
        Get-ChildItem -LiteralPath $OutDir -Filter '*.patch' -ErrorAction SilentlyContinue |
            Remove-Item -Force
    } else {
        New-Item -ItemType Directory -Path $OutDir | Out-Null
    }

    $startTag = (& git describe --all --always $BaseTag)
    Write-Host ("> git format-patch {0}..HEAD -o {1}" -f $BaseTag, $OutDir)
    & git format-patch "$BaseTag..HEAD" -o $OutDir --no-numbered | Out-Host
    if ($LASTEXITCODE -ne 0) { Write-Host 'format-patch FAILED' -ForegroundColor Red; exit 1 }

    $files = @(Get-ChildItem -LiteralPath $OutDir -Filter '*.patch' | Sort-Object Name)
    Write-Host ("{0} Patch(es) in {1} (Basis {2})" -f $files.Count, $OutDir, $startTag)
    Write-Host 'Hinweis: custom/patches/ mit committen, damit der Notfallweg im Repo liegt.'
}
finally { Pop-Location }
