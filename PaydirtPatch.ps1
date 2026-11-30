function Get-ByteHash([byte[]]$Bytes) {
    $algorithm = [Security.Cryptography.SHA256]::Create()
    try { return [BitConverter]::ToString($algorithm.ComputeHash($Bytes)).Replace('-', '').ToLowerInvariant() }
    finally { $algorithm.Dispose() }
}

function Get-PathHash([string]$Path) {
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Convert-Hex([string]$Hex) {
    if (($Hex.Length % 2) -ne 0 -or $Hex -notmatch '\A[0-9a-fA-F]*\z') {
        throw 'The package contains invalid hexadecimal patch data.'
    }
    $result = New-Object byte[] ($Hex.Length / 2)
    for ($index = 0; $index -lt $result.Length; $index++) {
        $result[$index] = [Convert]::ToByte($Hex.Substring($index * 2, 2), 16)
    }
    return ,$result
}

function Write-PaydirtExecutable([string]$OriginalPath, [string]$TargetPath, [object]$Spec, [object]$Variant, [string]$AssetFolder) {
    $payload = New-CabinetPayload $Spec $Variant $AssetFolder
    $old = [IO.File]::Open($OriginalPath, 'Open', 'Read', 'Read')
    try {
        if ($old.Length -ne [long]$Variant.inputSize -or $old.Length + $payload.LongLength -ne [long]$Variant.outputSize) {
            throw 'The Paydirt Slots build size failed verification.'
        }
        [long]$insert = $Variant.insertOffset
        if ($insert -lt 0 -or $insert -gt $old.Length) { throw 'Invalid Paydirt Slots payload location.' }
        $new = [IO.File]::Open($TargetPath, 'CreateNew', 'ReadWrite', 'None')
        try {
            $buffer = New-Object byte[] 131072
            while ($old.Position -lt $insert) {
                $count = [int][Math]::Min([long]$buffer.Length, ($insert - $old.Position))
                $read = $old.Read($buffer, 0, $count)
                if ($read -eq 0) { throw 'Unexpected end of the source executable.' }
                $new.Write($buffer, 0, $read)
            }
            $new.Write($payload, 0, $payload.Length)
            $old.CopyTo($new)
            [long]$previousEnd = 0
            foreach ($change in @($Variant.changes | Sort-Object { [long]$_.offset })) {
                $before = Convert-Hex $change.before
                $after = Convert-Hex $change.after
                [long]$at = $change.offset
                if ($before.Length -eq 0 -or $before.Length -ne $after.Length -or $at -lt $previousEnd -or $at -gt $insert - $before.LongLength) {
                    throw 'A Paydirt Slots edit has an invalid range.'
                }
                $new.Position = $at
                foreach ($byte in $before) {
                    if ($new.ReadByte() -ne $byte) { throw ('The original executable differs at offset ' + ($new.Position - 1)) }
                }
                $new.Position = $at
                $new.Write($after, 0, $after.Length)
                $previousEnd = $at + $after.LongLength
            }
            $new.Flush($true)
        }
        finally { $new.Dispose() }
    }
    finally { $old.Dispose() }
    if ((Get-PathHash $TargetPath) -ne $Variant.outputSha256) { throw 'The Paydirt Slots executable failed verification.' }
}
