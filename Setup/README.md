# SYNC_ElevatorFX の配布 ZIP

このフォルダーの make_release_zip.bat は、ビルド済みの Win64 Release 版を SYNC_ElevatorFX.zip に梱包し、SYNC_ElevatorFX.catalog.json の末尾のバージョンへ同梱 AUF2 の XXH3-128 を記録します。

## 作成手順

1. SYNC_ElevatorFX.dproj を Win64 Release でビルドします。標準の出力先は C:\ProgramData\aviutl2\Plugin\SYNC_ElevatorFX です。
2. xxhsum.exe を Win64\Dependencies\xxHash-0.8.4\ に配置するか、PATH に登録します。 [xxHash の Windows 版](https://github.com/Cyan4973/xxHash/releases/tag/v0.8.4)
3. Setup\make_release_zip.bat を実行します。配布 ZIP とカタログは Setup に出力されます。

ビルド済み本体と xxhsum.exe の場所を明示する例です。

~~~bat
Setup\make_release_zip.bat -ReleaseDirectory "D:\Release\SYNC_ElevatorFX" -XxhsumPath "D:\Tools\xxhsum.exe"
~~~

## 配布内容

~~~text
SYNC_ElevatorFX/
  SYNC_ElevatorFX.auf2
  README.md
  LICENSE
  COMPONENT_NOTICES.md
~~~

公開時はカタログ末尾のバージョンを本体の表示バージョンに、release_date を実際の公開日に合わせます。ZIP とカタログは同じバージョンの GitHub Release に添付します。

カタログによる導入と削除の単位は、製品専用の SYNC_ElevatorFX フォルダーです。
