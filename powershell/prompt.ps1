function global:prompt {
    # プロンプトの作業で終了状態が変わる前に記録する。
    $lastCommandSucceeded = $?
    # VS Code は独自のシェル統合を行う。Windows Terminal にだけ OSC 133 を送る。
    $terminalMarks = [bool]$env:WT_SESSION -and $env:TERM_PROGRAM -ne 'vscode'
    if ($terminalMarks) {
        $esc = [char]27
        $bel = [char]7
        $lastHistory = Get-History -Count 1
        if ($script:__dotfilesWtHistoryInitialized) {
            if ($lastHistory -and $lastHistory.Id -ne $script:__dotfilesWtLastHistoryId) {
                $status = if ($lastCommandSucceeded) { '0' } else { '1' }
                [Console]::Write("${esc}]133;D;$status$bel")
            } else {
                # 空 Enter や Ctrl+C では終了コードを付けない。
                [Console]::Write("${esc}]133;D$bel")
            }
        }
        [Console]::Write("${esc}]133;A$bel")
        $script:__dotfilesWtLastHistoryId = if ($lastHistory) { $lastHistory.Id } else { -1 }
        $script:__dotfilesWtHistoryInitialized = $true
    }

    $location = Get-Location
    $locationPath = $location.Path
    $homePath = $HOME.TrimEnd('\')
    $displayPath = $locationPath

    # ホームディレクトリ内は絶対パスの代わりに ~/ で表示する。
    # それ以外は C:\ などから始まるパスをそのまま表示する。
    if ($locationPath -ieq $homePath) {
        $displayPath = '~'
    }
    elseif ($locationPath.StartsWith($homePath + '\', [StringComparison]::OrdinalIgnoreCase)) {
        $displayPath = '~/' + $locationPath.Substring($homePath.Length + 1).Replace('\', '/')
    }

    # Git のブランチ名を表示する。Git 管理外では表示しない。
    # ファイルシステム以外（レジストリなど）では Git を呼び出さない。
    $branch = $null
    if ($location.Provider.Name -eq 'FileSystem' -and
        (Get-Command git -CommandType Application -ErrorAction SilentlyContinue)) {

        # Git の実行によって、直前のコマンドの終了コードを変えない。
        $previousExitCode = $global:LASTEXITCODE
        try {
            $branch = git -C $location.ProviderPath branch --show-current 2>$null
        }
        finally {
            $global:LASTEXITCODE = $previousExitCode
        }
    }

    # フォルダは水色、Git ブランチは紫色で表示する。
    Write-Host $displayPath -NoNewline -ForegroundColor Cyan
    if ($branch) {
        Write-Host " ($branch)" -NoNewline -ForegroundColor Magenta
    }

    # PowerShell は prompt 関数が返した文字列を入力待ちの記号に使う。
    $promptText = " $([char]0x276F) "
    if ($terminalMarks) {
        $promptText += "$([char]27)]133;B$([char]7)"
    }
    return $promptText
}

# 独自プロンプトの定義後に zoxide を初期化する。
# zoxide は現在の prompt を包んでフォルダの訪問を記録する。
if (Get-Command zoxide -CommandType Application -ErrorAction SilentlyContinue) {
    # このファイルを再読み込みすると、上で prompt が再定義される。
    # 初期化済みフラグを戻さないと zoxide がフックの再登録を省略するため、
    # 毎回新しい prompt に対して記録用フックを登録し直す。
    $global:__zoxide_hooked = 0
    Invoke-Expression (& { (zoxide init powershell | Out-String) })
}

# fnm が導入されている場合、PowerShell 起動時に Node.js の使用環境を設定する。
# --use-on-cd により .node-version 等があればディレクトリ移動時に切り替える。
# fnm が未導入なら既存のシェル動作を変えない。
if (Get-Command fnm -CommandType Application -ErrorAction SilentlyContinue) {
    fnm env --use-on-cd --shell powershell | Out-String | Invoke-Expression
}

# PSReadLine history search with fzf. Keep the default Ctrl+R behavior if unavailable.
if ((Get-Command fzf -CommandType Application -ErrorAction SilentlyContinue) -and
    (Get-Module -ListAvailable -Name PSFzf)) {
    Import-Module PSReadLine -ErrorAction Stop
    Import-Module PSFzf -ErrorAction Stop
    Set-PsFzfOption -PSReadlineChordReverseHistory 'Ctrl+r'
}

# lazygit shortcut; preserve another command already named lg.
if ((Get-Command lazygit -CommandType Application -ErrorAction SilentlyContinue) -and
    -not (Get-Command lg -ErrorAction SilentlyContinue)) {
    Set-Alias -Name lg -Value lazygit -Scope Global
}
