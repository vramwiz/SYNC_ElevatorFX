# ライセンスと共通基盤の由来

エレベーター演出（SYNC_ElevatorFX） Copyright (c) 2026 VRAMの魔術師

本体、同梱の Delphi 用 SDK、配布スクリプトは GPL-3.0-only です。ライセンスの全文は [LICENSE](LICENSE) を参照してください。

- **SYNC_WeatherFX** の Delphi プロジェクト、Win64 のビルド設定、DLL の公開関数、フィルターテーブル登録処理を継承しました。フィルターテーブルは SYNC_AquaFX、SYNC_ParticleFX、SYNC_Mine を経由して Syncroh2 / SYNC_Lyrics に由来します。
- **SYNC_StandFan** の自作 Delphi 用 SDK、カメラ対象の判定、法線付き頂点の送出と奥行き順の処理を参照しました。
- **SYNC_Elevator** の年代と種類のプリセット、かごと扉と表示の意匠、階数計算、字形、開閉・駆動・到着音を使いました。字形の共通部分は SYNC_Clock に由来します。
- **SYNC_Escalator** のメッシュ、透視投影と深度バッファ、歩行時の揺れ、視線移動を使いました。透視投影と経路の一部は SYNC_StepScene に由来します。

プラグインは Delphi RTL を使用します。形状・色・音はコードで生成しています。
