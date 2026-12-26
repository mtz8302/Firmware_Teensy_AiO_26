<#
tools/custom/status.ps1 - Kapitel-Check fuer steer_handmode

Siehe knowledge/CUSTOM_STEER_HANDMODE.md, Regeln 2.2 / 2.3 / 2.10.
Prueft, ob der Wieder-Einbau noch "billig" ist:

  1. Basis-Tag vorhanden?
  2. Abstand: Custom-Commits auf der Basis, vs. upstream/main und vs. PR-Branch
  3. Geaenderte Dateien: Custom-Bereich vs. Upstream
  4. Doku-Check : jede geaenderte Upstream-Datei steht in knowledge/CUSTOM_STEER_HANDMODE.md
  5. Marker-Check: jeder Diff-Hunk in einer Upstream-Datei enthaelt eine [HM-Zeile
  6. Liste der [HM-IDs im Code

Exitcode 0 = GRUEN, 1 = ROT
#>
param(
    [string]$BaseTag = 'base/pr63-cff8947',
    [string]$Doc     = 'knowledge/CUSTOM_STEER_HANDMODE.md'
)

$ErrorActionPreference = 'Stop'
$repo = (& git rev-parse --show-toplevel 2>$null)
if ($LASTEXITCODE -ne 0 -or -not $repo) { Write-Host 'ROT: kein Git-Repository'; exit 1 }
Push-Location $repo
try {
    $script:ok = $true
    function Fail([string]$msg) { $script:ok = $false; Write-Host "  ROT: $msg" -ForegroundColor Red }

    Write-Host '== Kapitel-Check steer_handmode =='
    $branch = (& git rev-parse --abbrev-ref HEAD)
    $head   = (& git rev-parse --short HEAD)
    Write-Host "Branch : $branch ($head)"

    # 1) Basis-Tag
    & git rev-parse --verify --quiet "refs/tags/$BaseTag" *> $null
    if ($LASTEXITCODE -eq 0) {
        $baseSha = (& git rev-parse --short "refs/tags/$BaseTag")
        Write-Host "Basis  : $BaseTag = $baseSha"
    } else {
        Fail "Basis-Tag '$BaseTag' fehlt (git tag $BaseTag <commit>)"
        $BaseTag = 'HEAD'
    }

    # 2) Abstand
    $cnt = (& git rev-list --count "$BaseTag..HEAD")
    Write-Host "Custom-Commits auf der Basis: $cnt"
    foreach ($ref in @('upstream/main', 'fork/feat/vwas-heading-bridge', 'fork/main')) {
        & git rev-parse --verify --quiet "refs/remotes/$ref" *> $null
        if ($LASTEXITCODE -eq 0) {
            $behind = (& git rev-list --count "HEAD..$ref")
            $ahead  = (& git rev-list --count "$ref..HEAD")
            Write-Host ("  vs {0,-32} : {1} dahinter, {2} davor" -f $ref, $behind, $ahead)
        }
    }

    # 3) geaenderte Dateien
    $changed = @(& git diff --name-only "$BaseTag..HEAD")
    $customRx = '^(lib/aio_custom/|tools/custom/|knowledge/|docs/|custom/patches/|\.gitignore$|\.github/|\.claude/|CLAUDE\.md$)'
    $upstreamFiles = @($changed | Where-Object { $_ -notmatch $customRx })
    $customFiles   = @($changed | Where-Object { $_ -match $customRx })
    Write-Host ("Dateien: {0} Custom-Bereich, {1} Upstream" -f $customFiles.Count, $upstreamFiles.Count)

    # 4) Doku-Check
    $docText = ''
    if (Test-Path -LiteralPath $Doc) { $docText = Get-Content -Raw -Encoding UTF8 -LiteralPath $Doc }
    else { Fail "Kapitel-Doku '$Doc' fehlt" }
    foreach ($f in $upstreamFiles) {
        $fwd = $f -replace '\\', '/'
        if ($docText.IndexOf($fwd) -lt 0) { Fail "Upstream-Datei ohne Doku-Eintrag in ${Doc}: $fwd" }
    }

    # 5) Marker-Check (jeder Hunk in einer Upstream-Datei braucht eine [HM-Zeile)
    foreach ($f in $upstreamFiles) {
        $diff = @(& git diff --unified=0 "$BaseTag..HEAD" -- $f)
        $hunkNo = 0; $hunkHasMarker = $false; $hunkHeader = ''
        foreach ($line in $diff) {
            if ($line -match '^@@') {
                if ($hunkNo -gt 0 -and -not $hunkHasMarker) { Fail ("Hunk ohne [HM-Marker in {0}: {1}" -f $f, $hunkHeader) }
                $hunkNo++
                $hunkHeader = $line
                $hunkHasMarker = $false
            } elseif ($line -match '^[+-]' -and $line -notmatch '^(\+\+\+|---)' -and $line -match '\[HM') {
                $hunkHasMarker = $true
            }
        }
        if ($hunkNo -gt 0 -and -not $hunkHasMarker) { Fail ("Hunk ohne [HM-Marker in {0}: {1}" -f $f, $hunkHeader) }
    }

    # 6) IDs im Code (nur Info)
    $ids = @(& git grep -h -E '\[HM[0-9A-Za-z]*' -- lib src 2>$null)
    $uniq = @($ids | ForEach-Object { if ($_ -match '\[HM[0-9A-Za-z]*') { $Matches[0] } } | Sort-Object -Unique)
    if ($uniq.Count -gt 0) { Write-Host ("Haken-IDs im Code: {0}" -f ($uniq -join ' ')) }
    else { Write-Host 'Haken-IDs im Code: (noch keine)' }

    Write-Host ''
    if ($script:ok) { Write-Host 'ERGEBNIS: GRUEN' -ForegroundColor Green; exit 0 }
    else            { Write-Host 'ERGEBNIS: ROT - erst Doku/Marker nachziehen (Regeln 2.2 / 2.3)' -ForegroundColor Red; exit 1 }
}
finally { Pop-Location }
