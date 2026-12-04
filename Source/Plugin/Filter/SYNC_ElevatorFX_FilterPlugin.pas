unit SYNC_ElevatorFX_FilterPlugin;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// オブジェクトを登録し、ホストから借りた映像・音声情報を各描画器に渡す。

interface

uses AviUtl2FilterTypes;

const
  ELEVATORFX_REQUIRED_VERSION = 2011600;

// DLL 所有の登録テーブルを返す。ホスト側で解放しない。
function GetElevatorFXFilterTable: PFILTER_PLUGIN_TABLE;
procedure SetElevatorFXHostVersion(Version: Cardinal);

implementation

uses
  System.SysUtils, System.SyncObjs, Winapi.Windows, PluginFilterTable,
  ElevatorFX_Settings, ElevatorFX_Parameters, ElevatorFX_Renderer, ElevatorFX_Audio;

type
  TElevatorSession = class
  private
    FLock: TCriticalSection;
    FRenderer: TElevatorRenderer;
  public
    constructor Create;
    destructor Destroy; override;
    function Draw(Video: PFILTER_PROC_VIDEO): Byte;
  end;

var
  TableRegistered, HasCameraAPI: Boolean;

procedure SetElevatorFXHostVersion(Version: Cardinal);
begin
  HasCameraAPI := Version >= 2011700;
end;

constructor TElevatorSession.Create;
begin
  inherited;
  FLock := TCriticalSection.Create;
  FRenderer := TElevatorRenderer.Create;
end;

destructor TElevatorSession.Destroy;
begin
  FRenderer.Free;
  FLock.Free;
  inherited;
end;

function TElevatorSession.Draw(Video: PFILTER_PROC_VIDEO): Byte;
var
  Settings: TFxSettings;
  Clock: Double;
begin
  FLock.Acquire;
  try
    Settings := ReadFxSettings;
    Clock := Limited(Video^.Object_^.Time,0,1E9,0);
    Result := FRenderer.Draw(Video,Settings,Clock,HasCameraAPI);
  finally
    FLock.Release;
  end;
end;

function SessionCreate(EffectID: Int64): Pointer; cdecl;
begin
  Result := nil;
  try
    Result := TElevatorSession.Create;
  except
    on E: Exception do OutputDebugString(PWideChar('SYNC_ElevatorFX create: '+E.Message));
  end;
end;

procedure SessionDestroy(EffectID: Int64; UserData: Pointer); cdecl;
begin
  try
    TElevatorSession(UserData).Free;
  except
    on E: Exception do OutputDebugString(PWideChar('SYNC_ElevatorFX destroy: '+E.Message));
  end;
end;

function ProcVideo(Video: PFILTER_PROC_VIDEO): Byte; cdecl;
begin
  Result := 0;
  if (Video = nil) or (Video^.Object_ = nil) or (Video^.UserData = nil) or
    not Assigned(Video^.SetImageData) then Exit;
  try
    Result := TElevatorSession(Video^.UserData).Draw(Video);
  except
    on E: Exception do OutputDebugString(PWideChar('SYNC_ElevatorFX video: '+E.Message));
  end;
end;

function ProcAudio(Audio: PFILTER_PROC_AUDIO): Byte; cdecl;
begin
  Result := 0;
  if (Audio = nil) or (Audio^.Object_ = nil) or not Assigned(Audio^.SetSampleData) then Exit;
  try
    Result := Ord(RenderElevatorAudio(Audio,ReadFxSettings));
  except
    on E: Exception do OutputDebugString(PWideChar('SYNC_ElevatorFX audio: '+E.Message));
  end;
end;

function GetElevatorFXFilterTable: PFILTER_PLUGIN_TABLE;
begin
  if not TableRegistered then
  begin
    SetupPluginTable(FILTER_FLAG_VIDEO or FILTER_FLAG_AUDIO or FILTER_FLAG_INPUT or FILTER_FLAG_USERDATA,
      'エレベーター演出','SYNC','エレベーター演出 / SYNC_ElevatorFX v0.1.0',ProcVideo,ProcAudio);
    RegisterFxParameters;
    GetPluginTable^.Func_Create := SessionCreate;
    GetPluginTable^.Func_Destroy := SessionDestroy;
    TableRegistered := True;
  end;
  Result := GetPluginTable;
end;

end.
