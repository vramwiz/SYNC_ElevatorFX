# SYNC_ElevatorFX 作業ノート

## プロジェクト

- Delphi のプロジェクト名は SYNC_ElevatorFX、グループは SYNC、登録名は「エレベーター演出」。本番は SYNC_ElevatorFX.dproj / SYNC_ElevatorFX.auf2 の1本。
- SYNC_WeatherFX のプロジェクト構成とビルド設定を継承した。プラグインの出力先を専用フォルダーに変更した。
- 初期設定は令和風・標準・一人称視点。参考画像に合わせて銀灰色の扉と壁、白い天井、濃い灰色の床にした。
- 立ち絵用の頂点は SYNC_StandFan と同様にホストの描画・カメラを通す。一人称用の透視投影は同一モデルを使い、表示サイズに合わせて内蔵カメラで描く。

## ビルド

Delphi 37.0 / Win64。プロジェクトルートで Debug、Release の順にビルドし、警告0・エラー0と AUF2 の更新を確認する。

~~~powershell
cmd /c 'call "C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\rsvars.bat" && msbuild SYNC_ElevatorFX.dproj /t:Rebuild /p:Config=Debug /p:Platform=Win64'
cmd /c 'call "C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\rsvars.bat" && msbuild SYNC_ElevatorFX.dproj /t:Rebuild /p:Config=Release /p:Platform=Win64'
~~~

- 出力先は Debug / Release 共通で C:\ProgramData\aviutl2\Plugin\SYNC_ElevatorFX\。初回は出力フォルダーを作成する。ビルド後イベントで DLL を AUF2 へコピーし、成功後に DLL を削除する。Release では RSM も削除する。
- コピー元の 1 行のビルド後イベント、DCU の出力先 Win64\Debug\DCU / Win64\Release\DCU、デバッガーホスト D:\aviutl2_v2.1.16\aviutl2.exe を引き継いだ。
- ユニット追加時は .dpr の in と .dproj の DCCReference を両方更新する。IDE の外から参照を変更した場合はプロジェクトを開き直す。

## ソースと文字コード

- Source/Lib は SDK 宣言とフィルターテーブルの項目登録。Source/Plugin/Filter はオブジェクトの登録、入力の正規化、描画資源の寿命を担当する。
- Source/Common の Timeline は扉・階数・視点の時刻、Model と Displays は共用メッシュ、Raster と Renderer は投影と送出、Audio は時刻に同期した音声を担当する。
- ユニット先頭に目的と責務を書く。公開処理には入力、出力、重要な副作用を記載する。必要に応じて値の単位、状態の有効範囲、所有権、保存対象も明記する。
- 日本語を含む .pas / .dpr / Windows PowerShell 用 .ps1 は UTF-8 BOM と CRLF を使う。約1,500行を目安に責務で分割する。
- SDK 型の順序・サイズ・配置を変更する場合は公式定義と照合する。ホスト所有ポインターはコールバックの間だけ借用する。Delphi 例外は DLL 境界で捕捉する。

## 検査

本番 AUF2 を検査用 EXE に読み込み、初期値、3モード、7年代×8種類、16種類の乗り場背景、開閉順、階数表示、逆シーク、音声を検査する。ポリゴンを送出するコールバックと一人称の画像コールバックをそれぞれ模擬する。

~~~powershell
New-Item -ItemType Directory -Path Win64\Verification\DCU -Force | Out-Null
Push-Location Tests
try {
  cmd /c 'call "C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\rsvars.bat" && dcc64 -B -N0..\Win64\Verification\DCU -E..\Win64\Verification ElevatorFX_Verification.dpr'
} finally {
  Pop-Location
}
.\Win64\Verification\ElevatorFX_Verification.exe 'C:\ProgramData\aviutl2\Plugin\SYNC_ElevatorFX\SYNC_ElevatorFX.auf2' .\Win64\Verification\Images
~~~

MSBuild と単体検査の結果は、AviUtl2 内のメニュー表示や立ち絵の合成の確認と区別する。

## 2026-12-04 立ち絵モードの反転と背景

- 「方向転換時間」に合わせて、立ち絵モードの3Dシーンをかご中央の周りに180度回す。
- 立ち絵モードの手すりとガラスの桟は内壁と面の向きを揃えた。かごの裏側から壁を省く構図で、部材だけが手前に見える現象を解消した。ホール背景が有効な場合は、かごと通路の周囲に床・壁・天井を描く。
- 検査用の AviUtl2 2.1.16 と AIMIRAI のフレーム取得で、正面・背面各10場面を確認した。確認画像は Win64\Verification\SpriteFrames にある。配置した AUF2 は画像取得に使った Release と同じハッシュ。


## 2026-12-04 乗車・閉扉・階数表示

- 背面立ち絵は開扉を離れた位置で待ち、かごへ入り切ってから180度回転する。正面立ち絵は閉扉を見せてから反転し、移動中は開口枠より内側に視点を置く。
- 一人称は閉扉まで水平を維持してから階数表示を見上げ、到着時には水平へ戻る。
- 動作確認は Delphi のデバッガーに設定された D:\aviutl2_v2.1.16\aviutl2.exe と AIMIRAI を使う。Debug と Release は警告・エラー0件。各モード9場面の実描画は Win64\Verification\BoardFrames に保存した。


## 2026-12-04 固定視点と昇降の描画

- 立ち絵の「かご内からホール」と「ホールからかご内」は、全区間でそれぞれ同じ向きに固定する。旧「自動切替」の項目は廃止し、旧値は「ホールからかご内」へフォールバックする。
- かごの頂点は乗降中も同じ寸法を保つ。ホール側を向いた構図は、出入口のある正面壁をホールの床と天井に接続し、側壁の区画を足した。
- 立ち絵の昇降中は昇降路を扉の隙間から描き、発進と停止の区間だけかごを上下させる。ホール側の階数表示は、近い構図から読めるよう扉脇に配置した。
- Delphi のホスト D:\aviutl2_v2.1.16\aviutl2.exe と AIMIRAI で、立ち絵の4組み合わせ各9場面と一人称6場面を確認した。確認画像は Win64\Verification\FixedFrames に保存した。


## 2026-12-04 正面立ち絵の進行

- 正面立ち絵はかごの内側から扉を見て開始する。開扉して乗車した後、滑らかに180度回転して扉のない壁を向く。正面立ち絵の「方向転換時間」を使い、背面立ち絵の視点セレクターは背面モードだけで表示する。
- かご中央の Z=0 を立ち絵の基準にし、投影の奥行きを調整して内側の画角にする。閉扉と到着時の開扉は時系列に沿って進め、画面はかごの奥壁を向いたままにする。開扉完了後は視線を保ってホール側へ退く。
- Delphi 指定の AviUtl2 と AIMIRAI で13場面を確認した。閉扉中の2枚と到着時開扉前後の2枚は、それぞれ同一のハッシュ。確認画像は Win64\Verification\FrontSequenceFrames\Native に保存した。


## 2026-12-04 背面立ち絵の乗降と正面立ち絵の降車

- 背面立ち絵は全開してからかご内へ進み、乗車完了後に180度回る。立ち絵のかごの原点は回転中も Z=0。閉扉・発進・停止・到着時の開扉は正面立ち絵と同じ時刻で進行し、開扉完了後にホールへ進む。
- 正面立ち絵は乗車中の構図を固定し、降車時は従来のようにホールへ滑らかに引く。
- Delphi 指定の AviUtl2 と AIMIRAI で正面立ち絵・背面立ち絵・一人称の26場面を確認した。正面の乗車中2フレームは一致し、降車途中の2フレームで構図が連続して変わることを確認した。


## Setup

Setup は SYNC_ElevatorFX 用。ビルド済みの Release AUF2、README、ライセンス、出典を SYNC_ElevatorFX.zip に収録し、同じ AUF2 の XXH3-128 をカタログに記録する。作成方法は [Setup/README.md](Setup/README.md) を参照する。

AviUtl2 の公開カタログでは概要を表示文字列35文字以内とし、既存の用途タグを優先する。配布物は製品専用フォルダーにまとめ、導入と削除はそのフォルダーを単位とする。

## 2026-12-04 出発階と到着階の背景

- 「フロア前」と「フロア後」を追加し、各種類の背景2案から出発階と到着階を個別に選べるようにした。種類ごとの選択を保存し、既存プロジェクトは各種類の最初の背景を使う。標準の最初の背景は従来のオフィス。
- Timeline が到着時刻から到着階を選び、Hall が乗り場の壁・通路・立ち絵用背景のメッシュを生成する。同じ階を指定した場合は、閉扉完了時に切り替える。
- Win64 の Debug と Release は警告・エラー0件。検査用 EXE では16背景を3視点で確認し、AviUtl2 2.1.17 と AIMIRAI では貨物用の背景2案を出発・到着で入れ替えた3視点12フレームと、6回の逆シークを確認した。実描画は `Win64\Verification\HallFrames\Native\Preview.png`。

## 2026-12-04 商業施設の通路

- 標準の「商業施設の通路」を、複数階の吹き抜け、ガラス手すり、青緑の床タイル、木調の店舗と衣料品の陳列がある3D背景に変更した。
- 検査用 EXE で3視点の乗降を確認した。改修前後で比較した95画像のうち、商業施設の画像1枚だけが変化した。確認画像は `Win64\Verification\Mall\Preview.png`。
