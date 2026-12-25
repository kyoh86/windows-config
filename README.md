# windows-config

## 現在の Windows 環境を棚卸しする

Windows PowerShell 5.1 でこのリポジトリのルートから実行する。
インストール手順を実行する必要はない。実行ポリシーの指定は起動するプロセスだけに適用する。

```powershell
# 初回は件数を表示して保存する
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\setup\inventory.ps1 -Save

# 直近の記録と比較する
$last = Get-ChildItem .\.inventory\windows-*.json | Sort-Object Name -Descending | Select-Object -First 1
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\setup\inventory.ps1 -Baseline $last.FullName
```

- 引数なしなら件数のみ表示する。比較時は追加を `+`、削除を `-` で示す。変更は削除と追加の組になる。比較時にも `-Save` を付けると新しい記録を残せる。
- 収集に失敗した区分は比較せず、終了コードが非ゼロになる。保存した場合は JSON の `failed` を確認し、次の比較には正常な記録を選ぶ。
- アプリはアンインストール登録と Appx を別々に数える。タスクは Microsoft フォルダ以外、サービスは Windows ディレクトリ外の実行ファイルを中心に抽出する。Firewall はグループのない有効な受信規則が対象。Startup と StartupApproved は登録名と承認フラグを別々に記録する。
- 環境変数は名前のみ、タスクは引数を除いた概要を保存する。Profiles は Stream Deck や OBS などの項目名、Settings は WSL、FancyZones、Windows Terminal、WezTerm の設定ファイルの SHA-256 を記録する。名前が同じプロファイル内の編集やタスク引数だけの変更などは検出できない。
- `.inventory/` は Git 対象外。JSON にはアプリ名、アカウント名や機器名などが含まれ得るため非公開で扱う。PC 移行に備え、必要な記録と実際の設定・データを別媒体にも保管する。JSON だけでは設定を復元できない。

## 設定を暗号化してバックアップする

Windows PowerShell 5.1 と 64 bit 版 7-Zip を使用する。アプリの設定変更を保存し、可能なら OBS や Stream Deck を終了してから実行する。スクリプトはアプリを停止しない。

```powershell
# 移行用。パスワードマネージャーなどに保存した半角英数字・記号16〜128文字（空白なし）を2回入力する
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\setup\backup.ps1

# この PC での一時保管用。毎回ランダムなパスワードを生成する
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\setup\backup.ps1 -LocalKey
```

[対象一覧](setup/backup.psd1) は保存元ごとの相対パスとタスクのフォルダ・名前で指定する。
Stream Deck の ProfilesV2 と ProfilesV3、OBS のプロファイル・シーン・全体設定、
.wslconfig、WezTerm、Windows Terminal、FancyZones のレイアウトとショートカット、
Inkdrop と WSL の起動タスク XML を収録する。指定先がない場合は失敗する。
対象は配信キーやマクロ、タスク引数を含み得る。入力ファイルや展開結果を Git に追加しない。

保存先は `%LOCALAPPDATA%\windows-config\backups`。ファイル名も暗号化した 7z を一時展開し、
収録ファイルの相対パスと SHA-256 がコピーと一致した場合にだけ保存する。
作業中は同じ親ディレクトリの `tmp-*` に平文が存在する。強制終了後は残存を確認する。
過去の世代は自動削除しない。

### 買い替え前の確認

1. **移行用の 7z を別媒体にコピーし、パスワードを別に保管する。** `-LocalKey` の同名 .dpapi は現在の Windows ユーザーで保護される。新 PC での復号に頼らず、旧 PC で次のコマンドを実行してパスワードを安全な場所に控えるか、移行用を作り直す。コマンドは画面にパスワードを表示するため、録画・画面共有・ログ記録中は実行しない。

    ```powershell
    $key = Read-Host '保存した .dpapi のフルパス'
    $secret = Get-Content -LiteralPath $key | ConvertTo-SecureString
    [Net.NetworkCredential]::new('', $secret).Password
    ```

2. 別媒体の 7z を空フォルダに展開し、必要なファイルが揃っているか確認する。移行時はアプリを導入して終了し、既存設定を退避してから UserProfile、AppData、LocalAppData をそれぞれ同名の環境変数の場所に対応させて必要なものを戻す。
3. Tasks の XML はタスクスケジューラで実行ユーザー、パス、引数、WSL 登録名を確認してから取り込む。Inkdrop は setup/inkdrop.ps1 での再登録と重複させない。サインイン・再起動時の動作を確認する。
4. WSL ディストリビューションのデータ、OBS の外部素材、プラグイン本体、Windows の資格情報、トンネル設定は別途移行する。アプリ固有のエクスポートも併用する。

## アプリを管理する

[setup/apps.psd1](setup/apps.psd1) で WinGet のソースとパッケージ ID ごとに方針を決める。
リポジトリのルートで次のコマンドを実行すると、現在の登録と照合して要確認の項目を表示する。アプリは変更しない。

```powershell
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -Command '& .\setup\apps.ps1 | Where-Object Status -in New,Review,NotExported'
```

| 表示 | 意味 | 定義のグループ |
|---|---|---|
| New | 新たに見つかった未分類の ID | 必要に応じて分類 |
| Review | 導入するか未決定 | Review |
| NotExported | 導入対象だが今回の export に含まれない | Install |
| Managed | 導入対象で export にも含まれる | Install |
| Ignore | ランタイムなど個別に導入しないもの | Ignore |

表示の `winget/Cloudflare.cloudflared` を次回から導入対象にする例では、`'winget/Cloudflare.cloudflared'` の行を `Review` から `Install` に移す。行末に `#` で理由を残せる。ID の重複はエラーになる。Review と Ignore はインストールも削除もしない。

```powershell
# アプリの導入予定のみ表示
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\setup\apps.ps1 -Install -WhatIf

# Install の行を順番に導入
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\setup\apps.ps1 -Install
```

setup/windows.ps1 も同じ導入処理を呼ぶ。こちらは従来どおり全体のアップグレードや設定変更も行う。
保存済みの WinGet export JSON を照合する場合は apps.ps1 に `-ExportFile ファイル名` を渡す。

WinGet が識別できないアプリや手動配置の exe は照合に出てこない。NotExported は未導入の確定情報ではない。
棚卸しの Apps、Appx、Manual も確認する。特に Stream Ended、WezTerm for Command Palette、ariadne、ATOK、JPKI、e-Tax、PowerChute、Yamaha AG Controller は個別に入手元と設定を確認する。

## インストール

インストール時の大まかな流れは次の通り

1. 基本的なツールのインストール
2. wingetを使ったインストール
3. 設定
4. WSLのインストール
5. その他のツールのインストール


### 1. 基本インストール

Windows Terminalのデフォルト（PowerShell）か、PowerShellの管理者権限じゃないとwingetにアクセスできないので、
まずWindows Terminalを使えるようにする。
また、各種設定が前提となるフォントを仮定しているので、フォントもインストールする。

- Windows Terminalのインストール
    1. PowerToysをインストール
    2. PowerToys Runで管理者権限でPowerShellを起動
    3. winget install Microsoft.WindowsTerminal
    4. 再起動

- Fontのインストール
  - PlemolJP HS: https://github.com/yuru7/PlemolJP

- Sudo for Windowsの有効化
    - https://learn.microsoft.com/ja-jp/windows/advanced-settings/sudo/#how-to-enable-sudo-for-windows
    - > Sudo for Windows を有効にするには、Settings > System > For Developers を開き、[sudo を有効にする] を [オン] に設定します。

- zenhan.exeのインストール
    - https://github.com/kyoh86/zenhan/releases

再起動する

### 2. 設定

- タスクバーの整理
- コントロールパネル > キーボード で入力速度の調整
- このリポジトリを `C:\Users\kyoh86\.config` にCloneする
- PowerToysの設定
    - 詳細はpower-toys-config.md

### 3. scriptを使ったインストール

このリポジトリにあるsetup/windows.ps1を呼ぶ

### 4. WSL Setup

```console
$ wsl --install --distribution="Ubuntu-24.04"
```

https://learn.microsoft.com/ja-jp/windows/wsl/wsl-config#wslconfig
