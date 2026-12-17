# SPDX-License-Identifier: 0BSD
# Committed drawing edits advance Revision. Pose moves advance only the pose revision.
[CmdletBinding()]
param(
    [Parameter(Position=0, ValueFromPipeline=$true)]
    [string]$Command = 'status',
    [uint32]$Revision = 0
)
begin {
    Set-StrictMode -Version Latest
    $ErrorActionPreference = 'Stop'
    $utf8 = [Text.UTF8Encoding]::new($false,$true)
    $client = [IO.Pipes.NamedPipeClientStream]::new('.', 'GenesisArtStudio.Live.v1',
        [IO.Pipes.PipeDirection]::InOut, [IO.Pipes.PipeOptions]::Asynchronous,
        [Security.Principal.TokenImpersonationLevel]::Identification)
    try {
        $client.Connect(1000)
        $reader = [IO.StreamReader]::new($client,$utf8,$false,65536,$true)
    } catch {
        $client.Dispose()
        throw "Cannot connect. Enable Live in the drawing window. $($_.Exception.Message)"
    }
    $received = $false
    $exchange = {
        try {
            $line = $Command.Trim()
            if (!$line -or $line -match '[\r\n]') { throw 'Supply one nonempty command per line.' }
            if ($line -cnotmatch '^(status$|pose$|capacity( history)?( gradients)?$|inspect-pixel |propose-edit |review-edit |edit-image |resolve-edit |check-seam |preview-isolate |preview-map |preview-map-variants |preview-next |guides$|selection$|layers$|brushes$|get |at |palette |sample |find-color )') {
                if (!$Revision) { throw 'Read status first and supply its revision with -Revision.' }
                $line = "$Revision $line"
            }
            $bytes = $utf8.GetBytes($line + [char]10)
            if ($bytes.Length -gt 65536) { throw 'The UTF-8 request exceeds 65536 bytes.' }
            $write = $client.WriteAsync($bytes,0,$bytes.Length)
            if (!$write.Wait(4000)) { throw 'Write timeout. Check status before retrying.' }
            $read = $reader.ReadLineAsync()
            if (!$read.Wait(4000)) { throw 'Reply timeout. Check status before retrying.' }
            $reply = $read.Result
            if (!$reply) { throw 'Studio disconnected. Check the drawing before retrying.' }
            if ($reply -cnotmatch '^ok ([0-9]+) ') { throw "Studio rejected the request. $reply" }
            if ($Revision -and $reply.EndsWith(' saved')) { $Revision = [uint32]$Matches[1] }
            Write-Output $reply
        } catch {
            $reader.Dispose()
            $client.Dispose()
            throw
        }
    }
}
process {
    $received = $true
    . $exchange
}
end {
    # Windows PowerShell -File can receive an empty redirected input stream.
    if (!$received -and $Command) { . $exchange }
    $reader.Dispose()
    $client.Dispose()
}
