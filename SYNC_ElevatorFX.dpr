library SYNC_ElevatorFX;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only

// エレベーター演出の AviUtl2 DLL 境界。登録と終了の入口を公開する。
// Delphi 例外は C コールバックの外へ漏らさない。

{$ALIGN 8}

uses
  AviUtl2FilterTypes in 'Source\Lib\AviUtl2FilterTypes.pas',
  PluginFilterTable in 'Source\Lib\FilterTable\PluginFilterTable.pas',
  Motion_Gaze in 'Source\Common\Motion_Gaze.pas',
  ElevatorFX_Settings in 'Source\Common\ElevatorFX_Settings.pas',
  ElevatorFX_Timeline in 'Source\Common\ElevatorFX_Timeline.pas',
  ElevatorFX_Mesh in 'Source\Common\ElevatorFX_Mesh.pas',
  ElevatorFX_Geometry in 'Source\Common\ElevatorFX_Geometry.pas',
  ElevatorFX_Displays in 'Source\Common\ElevatorFX_Displays.pas',
  ElevatorFX_Hall in 'Source\Common\ElevatorFX_Hall.pas',
  ElevatorFX_Model in 'Source\Common\ElevatorFX_Model.pas',
  ElevatorFX_Raster in 'Source\Common\ElevatorFX_Raster.pas',
  ElevatorFX_Renderer in 'Source\Common\ElevatorFX_Renderer.pas',
  ElevatorFX_Audio in 'Source\Common\ElevatorFX_Audio.pas',
  ElevatorFX_Parameters in 'Source\Plugin\Filter\ElevatorFX_Parameters.pas',
  SYNC_ElevatorFX_FilterPlugin in 'Source\Plugin\Filter\SYNC_ElevatorFX_FilterPlugin.pas';

{$R *.res}

// ホストのバージョンを確認し、DLL 所有の登録テーブルを初期化する。
// 非対応バージョンと初期化失敗は 0 を返す。
function InitializePlugin(Version: Cardinal): Byte; cdecl;
begin
  Result := 0;
  try
    if Version < ELEVATORFX_REQUIRED_VERSION then Exit;
    SetElevatorFXHostVersion(Version);
    GetElevatorFXFilterTable;
    Result := 1;
  except
    // 初期化失敗は戻り値でホストへ伝える。
  end;
end;

// 描画資源はホストのfunc_destroyでエフェクトごとに解放する。
procedure UninitializePlugin; cdecl;
begin
end;

// 公式 SDK 形式の最低対応バージョン番号を返す。
function RequiredVersion: Cardinal; cdecl;
begin
  Result := ELEVATORFX_REQUIRED_VERSION;
end;

// DLL 所有の登録テーブルを返す。取得失敗時は nil を返す。
function GetFilterPluginTable: PFILTER_PLUGIN_TABLE; cdecl;
begin
  Result := nil;
  try
    Result := GetElevatorFXFilterTable;
  except
    // 登録失敗時はテーブルを返さずホスト側へ判断を委ねる。
  end;
end;

exports
  RequiredVersion name 'RequiredVersion',
  InitializePlugin name 'InitializePlugin',
  UninitializePlugin name 'UninitializePlugin',
  GetFilterPluginTable name 'GetFilterPluginTable';

begin
end.
