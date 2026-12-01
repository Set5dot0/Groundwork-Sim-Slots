#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('Install', 'Remove')]
    [string]$Action,
    [string]$GameFolder
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
. (Join-Path $PSScriptRoot 'PaydirtPatch.ps1')
. (Join-Path $PSScriptRoot 'CabinetAssets.ps1')

$packageId = 'SetAName.PaydirtSlots'
$expectedSupport = @('PaydirtSlots.exe')
function Assert-Plain([string]$Path) {
    $item = Get-Item -LiteralPath $Path -Force
    if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
        throw ('This mod path is a link or reparse point: ' + $Path)
    }
}
function Get-SupportPath([string]$Root, [string]$Name) {
    if ($Name -cnotin $expectedSupport) { throw ('Unexpected helper file name: ' + $Name) }
    $path = $Root
    foreach ($piece in $Name.Split('/')) {
        $path = Join-Path $path $piece
        if (Test-Path -LiteralPath $path) { Assert-Plain $path }
    }
    return $path
}
function Test-SupportData([object[]]$Files) {
    if ($Files.Count -ne $expectedSupport.Count) { throw 'The Paydirt Slots package is missing the panel executable.' }
    foreach ($entry in $Files) {
        if ($entry.file -cnotin $expectedSupport -or $entry.sha256 -cnotmatch '^[a-f0-9]{64}$') {
            throw 'The Paydirt Slots helper manifest is invalid.'
        }
    }
    foreach ($name in $expectedSupport) {
        if (@($Files | Where-Object { $_.file -ceq $name }).Count -ne 1) { throw ('Missing or duplicate panel executable: ' + $name) }
    }
}
function Select-GameDirectory {
    Add-Type -AssemblyName System.Windows.Forms
    $picker = New-Object System.Windows.Forms.OpenFileDialog
    try {
        $picker.Title = 'Select game.exe in your Groundwork Simulator Steam installation'
        $picker.Filter = 'Groundwork Simulator (game.exe)|game.exe'
        if ($picker.ShowDialog() -ne 'OK') { return $null }
        return [IO.Path]::GetDirectoryName($picker.FileName)
    }
    finally { $picker.Dispose() }
}
function Assert-GameClosed([string]$Path) {
    foreach ($process in @(Get-Process -Name 'game' -ErrorAction SilentlyContinue)) {
        $running = $null
        try { $running = $process.Path } catch {}
        if ($running -and $running.Equals($Path, [StringComparison]::OrdinalIgnoreCase)) {
            throw 'Close Groundwork Simulator, then run this command again.'
        }
    }
}
function Copy-Verified([string]$From, [string]$To, [string]$Hash) {
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($To))
    [IO.File]::Copy($From, $To, $false)
    if ((Get-PathHash $To) -ne $Hash) { throw ('Copy failed verification: ' + $To) }
}
function New-LocalTemp([string]$Dir) {
    return Join-Path $Dir ('.paydirt-slots-' + [guid]::NewGuid().ToString('N') + '.tmp')
}
function Set-VerifiedExecutable([string]$Candidate, [string]$CandidateHash, [string]$BeforeHash) {
    Assert-GameClosed $game
    if ((Get-PathHash $Candidate) -ne $CandidateHash -or (Get-PathHash $game) -ne $BeforeHash) {
        throw 'The game changed while the installer was working. Close the game and retry.'
    }
    $displaced = New-LocalTemp $support
    # Preserve the exact version present at the instant of replacement. If Steam
    # updated it concurrently, recover the update while our own bytes are live.
    [IO.File]::Replace($Candidate, $game, $displaced)
    if ((Get-PathHash $displaced) -ne $BeforeHash) {
        if ((Get-PathHash $game) -eq $CandidateHash) {
            [IO.File]::Replace($displaced, $game, [System.Management.Automation.Language.NullString]::Value)
            throw 'The game changed during installation. Its concurrent update was restored.'
        }
        throw ('Another application changed the game. The displaced executable has been preserved at ' + $displaced)
    }
    if ((Get-PathHash $game) -ne $CandidateHash) {
        throw ('The game changed immediately after replacement. Its prior executable is also preserved at ' + $displaced)
    }
    [IO.File]::Delete($displaced)
}
function Read-InstallState {
    Assert-Plain $support
    if (!(Test-Path -LiteralPath $receipt -PathType Leaf)) {
        throw ('The folder ' + $support + ' already exists without a Paydirt Slots install record. Its contents were preserved.')
    }
    Assert-Plain $receipt
    $state = [IO.File]::ReadAllText($receipt) | ConvertFrom-Json
    if ($state.product -cne $packageId -or $state.format -ne 1 -or
        $state.outputSha256 -cnotmatch '^[a-f0-9]{64}$' -or $state.inputSha256 -cnotmatch '^[a-f0-9]{64}$') {
        throw 'The installed Paydirt Slots record is invalid.'
    }
    Test-SupportData @($state.supportFiles)
    return $state
}
function Assert-KnownState([object]$State) {
    if (!(@((@($spec.variants) + @($spec.legacyVariants)) | Where-Object {
        $_.inputSha256 -eq $State.inputSha256 -and $_.outputSha256 -eq $State.outputSha256
    }).Count -eq 1)) {
        throw 'This installation belongs to another release. Use its matching removal command first.'
    }
    $activeVariant = @($spec.variants | Where-Object {
        $_.inputSha256 -eq $State.inputSha256 -and $_.outputSha256 -eq $State.outputSha256
    })
    $trustedSupport = $spec.supportFiles
    if ($activeVariant.Count -eq 0) { $trustedSupport = $spec.legacySupportFiles }
    foreach ($file in @($State.supportFiles)) {
        if (!(@($trustedSupport | Where-Object { $_.file -ceq $file.file -and $_.sha256 -ceq $file.sha256 }).Count -eq 1)) {
            throw 'The installed helper manifest belongs to a different Paydirt Slots release.'
        }
    }
}
function Test-OrRepairSupport([object[]]$Files) {
    foreach ($entry in $Files) {
        $target = Get-SupportPath $support $entry.file
        if (![IO.File]::Exists($target)) {
            $source = Get-SupportPath $PSScriptRoot $entry.file
            $tmp = New-LocalTemp $support
            try {
                Copy-Verified $source $tmp $entry.sha256
                [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($target))
                [IO.File]::Move($tmp, $target)
            }
            finally { if ([IO.File]::Exists($tmp)) { [IO.File]::Delete($tmp) } }
        }
        if ((Get-PathHash $target) -ne $entry.sha256) {
            throw ('The panel executable was changed: ' + $target + '. To restore it, move the changed file elsewhere and run Install again.')
        }
    }
}
function Remove-EmptyFolder([string]$Path) {
    if ([IO.Directory]::Exists($Path)) {
        Assert-Plain $Path
        if (@([IO.Directory]::EnumerateFileSystemEntries($Path)).Count -eq 0) {
            [IO.Directory]::Delete($Path, $false)
        }
    }
}

$mutex = $null
$held = $false
$stage = $null
$candidate = $null
try {
    if (!$GameFolder) { $GameFolder = Select-GameDirectory }
    if (!$GameFolder) { return }
    $folder = Get-Item -LiteralPath $GameFolder -Force
    if ($folder -isnot [IO.DirectoryInfo]) { throw 'Select the folder containing the installed game.exe.' }
    $game = Join-Path $folder.FullName 'game.exe'
    if (![IO.File]::Exists($game)) { throw 'Select the Groundwork Simulator folder containing game.exe.' }
    Assert-Plain $game
    $support = Join-Path $folder.FullName 'Paydirt_Slots'
    $receipt = Join-Path $support 'install.json'
    $backup = Join-Path $support 'game.before-paydirt.bak'
    $mutexName = 'SetAName_PaydirtSlots_' + (Get-ByteHash ([Text.Encoding]::UTF8.GetBytes($folder.FullName.ToUpperInvariant())))
    $mutex = New-Object Threading.Mutex($false, $mutexName)
    try { $held = $mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $held = $true }
    if (!$held) { throw 'Another Paydirt Slots installation or removal is already running for this game.' }
    $spec = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'Paydirt_Patch_Data.json')) | ConvertFrom-Json
    Test-SupportData @($spec.supportFiles)
    $state = $null
    if (Test-Path -LiteralPath $support) {
        $state = Read-InstallState
        Assert-KnownState $state
    }
    if ($Action -eq 'Remove' -and !$state) { Write-Host 'The slot machine mod is already removed.'; return }
    $current = Get-PathHash $game

    if ($Action -eq 'Remove') {
        Assert-GameClosed $game
        if (Test-Path -LiteralPath $backup) { Assert-Plain $backup }
        if ($current -eq $state.outputSha256) {
            if (![IO.File]::Exists($backup) -or (Get-PathHash $backup) -ne $state.inputSha256) {
                throw 'The original executable backup is missing or modified. The game and installed support were preserved.'
            }
            $candidate = New-LocalTemp $support
            Copy-Verified $backup $candidate $state.inputSha256
            Set-VerifiedExecutable $candidate $state.inputSha256 $current
        } elseif ($current -ne $state.inputSha256) {
            Write-Host 'Steam or another mod changed game.exe. Keeping the executable that is there now.'
        }
        foreach ($entry in @($state.supportFiles)) {
            $target = Get-SupportPath $support $entry.file
            if ([IO.File]::Exists($target)) {
                if ((Get-PathHash $target) -eq $entry.sha256) { [IO.File]::Delete($target) }
                else { Write-Host ('Keeping changed file: ' + $target) }
            }
        }
        if ([IO.File]::Exists($backup)) {
            if ((Get-PathHash $backup) -eq $state.inputSha256) { [IO.File]::Delete($backup) }
            else { Write-Host ('Keeping changed backup: ' + $backup) }
        }
        [IO.File]::Delete($receipt)
        Remove-EmptyFolder $support
        Write-Host 'Paydirt Slots removed.'
        return
    }

    if (![IO.File]::Exists((Join-Path $folder.FullName 'assets.pak'))) {
        throw 'Select the Groundwork Simulator installation containing game.exe and assets.pak.'
    }
    if ($state) {
        if (@($spec.variants | Where-Object {
            $_.inputSha256 -eq $state.inputSha256 -and $_.outputSha256 -eq $state.outputSha256
        }).Count -eq 0) {
            throw 'To update Paydirt Slots, run Remove_Paydirt.cmd, then run Install_Paydirt.cmd again.'
        }
        if ($current -ne $state.outputSha256 -and $current -ne $state.inputSha256) {
            throw 'Steam or another mod changed game.exe. This installer will not replace that build. Run Remove_Paydirt.cmd to clear the previous install record, then install against a supported game executable.'
        }
        Assert-Plain $backup
        if ((Get-PathHash $backup) -ne $state.inputSha256) { throw 'The original executable backup was modified.' }
        Test-OrRepairSupport @($state.supportFiles)
        if ($current -eq $state.outputSha256) { Write-Host 'Paydirt Slots already installed. Launch Groundwork normally in Steam.'; return }
    }
    $variants = @($spec.variants | Where-Object { $_.inputSha256 -eq $current })
    if ($variants.Count -ne 1 -or $variants[0].kind -notin @('original','stock','menu-selector')) {
        throw ('Unsupported game.exe. This installer supports Groundwork ' + $spec.gameVersion + ' stock and its verified Menu Map Selector build. Choose your Steam installation. Other versions and executable mods were left alone.')
    }
    Assert-GameClosed $game
    $variant = $variants[0]
    if (!$state) {
        $stage = Join-Path $folder.FullName ('.paydirt-slots-stage-' + [guid]::NewGuid().ToString('N'))
        [void][IO.Directory]::CreateDirectory($stage)
        foreach ($entry in @($spec.supportFiles)) {
            $from = Get-SupportPath $PSScriptRoot $entry.file
            Copy-Verified $from (Join-Path $stage $entry.file) $entry.sha256
        }
        Copy-Verified $game (Join-Path $stage 'game.before-paydirt.bak') $current
        $receiptData = [ordered]@{product=$packageId; format=1; inputSha256=$current; outputSha256=$variant.outputSha256; supportFiles=@($spec.supportFiles)}
        [IO.File]::WriteAllText((Join-Path $stage 'install.json'),($receiptData | ConvertTo-Json -Depth 5))
        $candidate = New-LocalTemp $stage
        Write-PaydirtExecutable $game $candidate $spec $variant $PSScriptRoot
        $candidateName = [IO.Path]::GetFileName($candidate)
        [IO.Directory]::Move($stage, $support)
        $candidate = Join-Path $support $candidateName
        $stage = $null
    }
    else {
        $candidate = New-LocalTemp $support
        Write-PaydirtExecutable $game $candidate $spec $variant $PSScriptRoot
    }
    Set-VerifiedExecutable $candidate $variant.outputSha256 $current
    Write-Host 'Paydirt Slots installed. Launch Groundwork through Steam. In Machine Dealer > Machines & Equipment, choose Paydirt Slot Machine.'
}
catch {
    [Console]::Error.WriteLine($_.Exception.Message)
    exit 1
}
finally {
    if ($candidate -and [IO.File]::Exists($candidate)) { [IO.File]::Delete($candidate) }
    if ($stage -and [IO.Directory]::Exists($stage)) { [IO.Directory]::Delete($stage, $true) }
    if ($held) { $mutex.ReleaseMutex() }
    if ($mutex) { $mutex.Dispose() }
}
