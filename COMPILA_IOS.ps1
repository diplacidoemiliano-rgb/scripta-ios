$ErrorActionPreference = 'Stop'
try {
    Write-Host 'SCRIPTA iOS 43 - compilazione remota Codemagic'
    $app = Read-Host 'Application ID Codemagic'
    if ($app -notmatch '^[a-zA-Z0-9_-]+$') { throw 'Application ID non valido' }
    $branch = Read-Host 'Branch GitHub (Invio = main)'
    if (-not $branch) { $branch = 'main' }
    $mode = Read-Host '1 = verifica senza firma; 2 = IPA TestFlight (Invio = 1)'
    $workflow = if ($mode -eq '2') { 'ios-testflight' } else { 'ios-verifica' }
    $secret = Read-Host 'API token Codemagic (non viene salvato)' -AsSecureString
    $ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secret)
    try { $token = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr)
        $body = @{appId=$app;workflowId=$workflow;branch=$branch} | ConvertTo-Json -Compress
        $r = Invoke-RestMethod -Uri 'https://api.codemagic.io/builds' -Method Post -Headers @{'x-auth-token'=$token} -ContentType 'application/json' -Body $body
        if (-not $r.buildId) { throw 'Risposta senza buildId' }
        Write-Host ('Build richiesta: '+$r.buildId)
        Start-Process ('https://codemagic.io/app/'+$app+'/build/'+$r.buildId)
    } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr); Remove-Variable token -ErrorAction SilentlyContinue }
    exit 0
} catch { Write-Host ('Errore: '+$_.Exception.Message); exit 1 }
