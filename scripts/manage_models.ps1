param(
    [Parameter(Mandatory=$true)][ValidateSet('init','add','remove','sync')]
    [string]$Action,
    [string]$Model,
    [string]$Container,
    [string]$ModelsFile,
    [string]$LogFile,
    [string]$DefaultModel
)

function Write-ProjectLog([string]$Message) {
    if (-not $LogFile) { return }
    $sgt = [System.TimeZoneInfo]::ConvertTimeBySystemTimeZoneId((Get-Date).ToUniversalTime(), 'Singapore Standard Time')
    Add-Content -Path $LogFile -Value ('- ' + $sgt.ToString('yyyy-MM-dd HH:mm:ss') + ' SGT - ' + $Message)
}

function Get-WantedModels {
    if (-not (Test-Path $ModelsFile)) { return @() }
    Get-Content $ModelsFile |
        Where-Object { $_ -match '^- ' } |
        ForEach-Object { ($_ -replace '^- ', '').Trim() } |
        Where-Object { $_ -ne '' }
}

function Save-WantedModels([string[]]$Models) {
    $header = @(
        '# Current Models',
        '',
        'This file tracks which Ollama models should be installed in this portable instance.',
        'Whenever a model is pulled or removed via the launcher (option [1]/[4] in the menu),',
        'this list is updated automatically -- you should not need to edit it by hand.',
        '',
        'On every startup, the launcher reads this list and automatically pulls any model that',
        'is listed here but not yet present in `models/`. This means the list is the source of',
        'truth for "what should be installed" -- if you move this folder to a new machine (or',
        'someone deletes a blob in `models/` by hand), running the launcher again will restore',
        'everything listed below.',
        '',
        '## Installed Models',
        ''
    )
    $sorted = @($Models | Where-Object { $_ -ne '' } | Sort-Object -Unique)
    $lines = $header + ($sorted | ForEach-Object { "- $_" })
    Set-Content -Path $ModelsFile -Value $lines -Encoding utf8
}

switch ($Action) {
    'init' {
        if (-not (Test-Path $ModelsFile)) {
            $models = @()
            if ($DefaultModel) { $models = @($DefaultModel) }
            Save-WantedModels $models
        }
    }
    'add' {
        $models = @(Get-WantedModels)
        if ($models -notcontains $Model) {
            $models += $Model
            Save-WantedModels $models
        }
    }
    'remove' {
        $models = @(Get-WantedModels) | Where-Object { $_ -ne $Model }
        Save-WantedModels $models
    }
    'sync' {
        $models = @(Get-WantedModels)
        if ($models.Count -eq 0) { break }
        $installedRaw = docker exec $Container ollama list 2>$null
        $installed = @()
        if ($installedRaw) {
            $installed = @($installedRaw | Select-Object -Skip 1 | ForEach-Object { ($_ -split '\s+')[0] } | Where-Object { $_ -ne '' })
        }
        foreach ($m in $models) {
            $found = $false
            foreach ($i in $installed) {
                if ($i -eq $m -or $i -eq ($m + ':latest')) { $found = $true; break }
            }
            if (-not $found) {
                Write-Host "Installing missing model: $m ..."
                docker exec $Container ollama pull $m
                if ($LASTEXITCODE -eq 0) {
                    Write-ProjectLog "Auto-installed missing model $m (per documents/current_models.md)"
                }
            }
        }
    }
}
