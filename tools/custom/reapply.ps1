<#
tools/custom/reapply.ps1 - Kapitel steer_handmode auf einen neuen Upstream-Stand schieben

Siehe knowledge/CUSTOM_STEER_HANDMODE.md, Abschnitt 3 (Wieder-Einbau).

Ablauf:
  1. Arbeitsverzeichnis muss sauber sein
  2. git fetch upstream fork --tags   (ausser -NoFetch)
  3. git rebase --onto <Onto> <BaseTag> <Branch>
  4. Basis-Tag auf den neuen Basis-Commit setzen (damit "BaseTag..HEAD" das Kapitel bleibt)
  5. pio run -e teensy41              (ausser -NoBuild)
  6. tools/custom/status.ps1

Beispiele:
  powershell -File tools/custom/reapply.ps1 -Onto upstream/main
  powershell -File tools/custom/reapply.ps1 -Onto fork/feat/vwas-heading-bridge
  powershell -File tools/custom/reapply.ps1 -Onto upstream/main -DryRun
#>
param(
    [string]$Onto    = 'upstream/main',
    [string]$BaseTag = 'base/pr63-cff8947',
    [string]$Branch  = 'steer_handmode',
    [switch]$NoFetch,
    [switch]$NoBuild,
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
$repo = (& git rev-parse --show-toplevel 2>$null)
if ($LASTEXITCODE -ne 0 -or -not $repo) { Write-Host 'Abbruch: kein Git-Repository'; exit 1 }
Push-Location $repo
try {
    function Run([string]$cmd, [string[]]$gitArgs) {
        Write-Host ("> git {0}" -f ($gitArgs -join ' '))
        if ($DryRun) { return 0 }
        & git @gitArgs
        return $LASTEXITCODE
    }

    # 1) sauberes Arbeitsverzeichnis
    $dirty = @(& git status --porcelain)
    if ($dirty.Count -gt 0) {
        Write-Host 'Abbruch: Arbeitsverzeichnis nicht sauber:' -ForegroundColor Red
        $dirty | Select-Object -First 10 | ForEach-Object { Write-Host "  $_" }
        Write-Host '  -> commit/stash zuerst (Feld-Logs/Logs sind per .gitignore ausgenommen)'
        exit 1
    }

    # Branch muss ausgecheckt sein
    $cur = (& git rev-parse --abbrev-ref HEAD)
    if ($cur -ne $Branch) { Write-Host "Abbruch: aktueller Branch ist '$cur', erwartet '$Branch' (git switch $Branch)"; exit 1 }

    # 2) holen
    if (-not $NoFetch) {
        Run 'fetch' @('fetch', 'upstream', 'fork', '--tags') | Out-Null
    }

    & git rev-parse --verify --quiet "refs/tags/$BaseTag" *> $null
    if ($LASTEXITCODE -ne 0) { Write-Host "Abbruch: Basis-Tag '$BaseTag' fehlt"; exit 1 }
    $oldBase = (& git rev-parse "$BaseTag")
    & git rev-parse --verify --quiet "$Onto" *> $null
    if ($LASTEXITCODE -ne 0) { Write-Host "Abbruch: Ziel '$Onto' unbekannt (fetch vergessen?)"; exit 1 }
    $newBase = (& git rev-parse $Onto)

    Write-Host ("Basis alt : {0} ({1})" -f $oldBase.Substring(0, 7), $BaseTag)
    Write-Host ("Basis neu : {0} ({1})" -f $newBase.Substring(0, 7), $Onto)
    $n = (& git rev-list --count "$oldBase..HEAD")
    Write-Host ("Custom-Commits, die mitwandern: {0}" -f $n)

    if ($oldBase -eq $newBase) { Write-Host 'Basis ist bereits aktuell - nichts zu tun.'; exit 0 }

    # 3) rebase
    $rc = Run 'rebase' @('rebase', '--onto', $newBase, $oldBase, $Branch)
    if ($DryRun) { Write-Host 'DryRun: Ende.'; exit 0 }
    if ($rc -ne 0) {
        Write-Host 'Rebase-Konflikt. Bearbeiten, dann "git rebase --continue" (oder --abort).' -ForegroundColor Yellow
        Write-Host 'Danach erneut: tools/custom/status.ps1 + Kapitel-Doku (Rebase-Chronik) nachziehen.'
        exit 1
    }

    # 4) Basis-Tag auf den neuen Basis-Commit umsetzen
    & git tag -f $BaseTag $newBase | Out-Null
    Write-Host ("Basis-Tag '{0}' -> {1}" -f $BaseTag, $newBase.Substring(0, 7))

    # 5) bauen
    if (-not $NoBuild) {
        if (Get-Command pio -ErrorAction SilentlyContinue) {
            Write-Host '> pio run -e teensy41'
            & pio run -e teensy41
            if ($LASTEXITCODE -ne 0) { Write-Host 'Build FAILED' -ForegroundColor Red; exit 1 }
        } else {
            Write-Host 'Hinweis: pio nicht im PATH - Build bitte manuell: pio run -e teensy41' -ForegroundColor Yellow
        }
    }

    # 6) Kapitel-Check
    & powershell -NoProfile -File (Join-Path $repo 'tools/custom/status.ps1')
    exit $LASTEXITCODE
}
finally { Pop-Location }
