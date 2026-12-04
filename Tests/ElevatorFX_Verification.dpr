program ElevatorFX_Verification;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 本番 AUF2 の画像、ポリゴン、PCM コールバックをテストする。

{$APPTYPE CONSOLE}
{$POINTERMATH ON}

uses
  System.SysUtils, System.Math, System.Classes, System.Hash, Winapi.Windows,
  AviUtl2FilterTypes in '..\Source\Lib\AviUtl2FilterTypes.pas',
  ElevatorFX_Settings in '..\Source\Common\ElevatorFX_Settings.pas',
  ElevatorFX_Timeline in '..\Source\Common\ElevatorFX_Timeline.pas',
  Motion_Gaze in '..\Source\Common\Motion_Gaze.pas';

type
  TRequired = function: Cardinal; cdecl;
  TInitialize = function(Version: Cardinal): Byte; cdecl;
  TUninitialize = procedure; cdecl;
  TGetTable = function: PFILTER_PLUGIN_TABLE; cdecl;
  PEntry = ^Pointer;
  PItemHeader = ^TItemHeader;
  TItemHeader = record
    Kind, Name: PWideChar;
  end;
  PVertex = ^TVertexColorNorm;

var
  Dll: HMODULE;
  Table: PFILTER_PLUGIN_TABLE;
  Scene: TSCENE_INFO;
  Obj: TOBJECT_INFO;
  Video: TFILTER_PROC_VIDEO;
  Audio: TFILTER_PROC_AUDIO;
  Data: TMemoryStream;
  Pixels: TBytes;
  Width,Height,AnchorCount,CameraCalls,SampleChannels: Integer;
  Sprite, Culling, AudioHasSound: Boolean;
  OutDir: string;

procedure Check(Passed: Boolean; const Reason: string);
begin
  if not Passed then raise Exception.Create(Reason);
end;

function Item(const Name, Kind: string): Pointer;
var
  Entry: PEntry;
begin
  Entry := PEntry(Table^.Items);
  while Entry^ <> nil do
  begin
    if string(PItemHeader(Entry^)^.Name) = Name then
    begin
      Check(string(PItemHeader(Entry^)^.Kind) = Kind,'Item type: '+Name);
      Exit(Entry^);
    end;
    Inc(Entry);
  end;
  raise Exception.Create('Missing item: '+Name);
end;

procedure SetSelect(const Name: string; Value: Integer);
begin
  PFILTER_ITEM_SELECT(Item(Name,'select'))^.Value := Value;
end;

procedure SetTrack(const Name: string; Value: Double);
begin
  PFILTER_ITEM_TRACK(Item(Name,'track'))^.Value := Value;
end;

procedure SetCheck(const Name: string; Value: Boolean);
begin
  PFILTER_ITEM_CHECK(Item(Name,'check'))^.Value := Ord(Value);
end;

procedure SetImage(Buffer: PPIXEL_RGBA; W,H: Integer); cdecl;
begin
  Check(Buffer <> nil,'Missing image buffer');
  Width := W;
  Height := H;
  if Sprite then
    Check((W = 1) and (H = 1) and (Buffer^.A = 255),'DrawPoly media image')
  else
  begin
    Check((W = Scene.Width) and (H = Scene.Height),'POV scene dimensions');
    SetLength(Pixels,W*H*SizeOf(TPIXEL_RGBA));
    Move(Buffer^,Pixels[0],Length(Pixels));
  end;
end;

procedure SetAnchor(W,H: Integer); cdecl;
begin
  Check((W = 0) and (H = 0),'Fixed editing anchor');
  Inc(AnchorCount);
end;

procedure SetCulling(Enabled: Boolean); cdecl;
begin
  Culling := Enabled;
end;

function GetCameraMode: Integer; cdecl;
begin
  Inc(CameraCalls);
  Result := 1;
end;

function DrawPoly(Kind: Integer; Buffer: Pointer; Count: Integer; Resource: PWideChar): Boolean; cdecl;
begin
  Check((Kind = VERTEX_TRIANGLE_COLOR_NORM) and Culling and (Width = 1) and
    (Resource = nil) and (Count > 0) and (Count mod 3 = 0) and (Count <= 12288),'DrawPoly ABI');
  Data.WriteBuffer(Buffer^,Count*SizeOf(TVertexColorNorm));
  Result := True;
end;

procedure SetSamples(Buffer: System.PSingle; Channel: Integer); cdecl;
var
  I: Integer;
begin
  Check((Buffer <> nil) and (Channel = SampleChannels),'Audio channel order');
  Inc(SampleChannels);
  for I := 0 to Obj.SampleNum-1 do
  begin
    Check(InRange(Buffer[I],-1.0,1.0),'PCM range');
    AudioHasSound := AudioHasSound or (Abs(Buffer[I]) > 0.0001);
  end;
end;

function Render(Clock: Double): Cardinal;
begin
  Obj.Time := Clock;
  Obj.Frame := Round(30*Clock);
  Width := 0;
  Height := 0;
  Data.Clear;
  Check(Table^.Func_Proc_Video(@Video) = Byte(not Sprite),'Video callback at '+FloatToStr(Clock));
  if Sprite then
  begin
    Check((Data.Size > 0) and not Culling,'Sprite output and culling restored');
    Result := Cardinal(THashBobJenkins.GetHashValue(Data.Memory^,Data.Size));
  end
  else
  begin
    Check((Width > 0) and (Height > 0),'POV image uploaded');
    Result := Cardinal(THashBobJenkins.GetHashValue(Pixels[0],Length(Pixels)));
  end;
end;

procedure SaveFrame(const Name: string);
var
  Header: TBitmapFileHeader;
  Info: TBitmapInfoHeader;
  Stream: TFileStream;
  I: Integer;
  RGB: TBytes;
begin
  if OutDir = '' then Exit;
  Header := Default(TBitmapFileHeader);
  Info := Default(TBitmapInfoHeader);
  Header.bfType := $4D42;
  Header.bfOffBits := SizeOf(Header)+SizeOf(Info);
  Header.bfSize := Header.bfOffBits+Length(Pixels);
  Info.biSize := SizeOf(Info);
  Info.biWidth := Width;
  Info.biHeight := -Height;
  Info.biPlanes := 1;
  Info.biBitCount := 32;
  SetLength(RGB,Length(Pixels));
  for I := 0 to Width*Height-1 do
  begin
    RGB[4*I] := Pixels[4*I+2];
    RGB[4*I+1] := Pixels[4*I+1];
    RGB[4*I+2] := Pixels[4*I];
    RGB[4*I+3] := Pixels[4*I+3];
  end;
  Stream := TFileStream.Create(IncludeTrailingPathDelimiter(OutDir)+Name+'.bmp',fmCreate);
  try
    Stream.WriteBuffer(Header,SizeOf(Header));
    Stream.WriteBuffer(Info,SizeOf(Info));
    Stream.WriteBuffer(RGB[0],Length(RGB));
  finally
    Stream.Free;
  end;
end;

function HasDoor(HallToCab: Boolean): Boolean;
var
  Vertex: PVertex;
  I: Integer;
  Z0,Z1: Single;
begin
  Z0 := -466;
  Z1 := -463;
  if not HallToCab then
  begin
    Z0 := 463;
    Z1 := 466;
  end;
  Vertex := Data.Memory;
  for I := 0 to Data.Size div SizeOf(TVertexColorNorm)-1 do
  begin
    if (Abs(Vertex^.X) < 2) and (Abs(Vertex^.NZ) > 0.99) and InRange(Vertex^.Z,Z0,Z1) then Exit(True);
    Inc(Vertex);
  end;
  Result := False;
end;

function MinimumZ: Single;
var
  I: Integer;
  V: PVertex;
begin
  V := Data.Memory;
  Result := V^.Z;
  for I := 0 to Data.Size div SizeOf(TVertexColorNorm)-1 do
  begin
    Check(not IsNan(V^.Z) and not IsInfinite(V^.Z),'Finite model vertices');
    Result := Min(Result,V^.Z);
    Inc(V);
  end;
end;

function DefaultTiming: TSchedule;
var
  S: TFxSettings;
  Mode: TPerformance;
  TurnAt, Quarter, Half: Double;
  Stage: TTiming;
begin
  S := Default(TFxSettings);
  S.FromFloor := -1;
  S.ToFloor := 1;
  S.EyeHeight := DefaultEyeHeight;
  for Stage := Low(TTiming) to High(TTiming) do S.Timing[Stage] := TRACK_TIMING[Stage].Initial;
  Result := MakeSchedule(S);
  Check(SameValue(Result.Finish,11.55,1E-7),'Default running time');
  Check(FloorLabel(EvaluatePose(S,Result,Result.StartTravel).FloorIndex) = 'B1','Start floor');
  Check(FloorLabel(EvaluatePose(S,Result,Result.Arrive).FloorIndex) = '1F','Skip floor zero');
  Check(SameValue(EvaluatePose(S,Result,Result.StartTurn).CameraZ,0.0,1E-7),'Boarding reaches cabin center');
  Check(SameValue(EvaluatePose(S,Result,Result.StartClose).Yaw,Pi,1E-7),'Turn finishes before closing');
  Check(SameValue(EvaluatePose(S,Result,Result.StartTravel).DoorOpen,0.0,1E-7),'Closed before moving');
  Check(SameValue(EvaluatePose(S,Result,Result.Finish+50).DoorOpen,1.0,1E-7),'Door stays open');
  Check(SameValue(EvaluatePose(S,Result,Result.Arrive).Yaw,Pi,1E-7) and
    (EvaluatePose(S,Result,Result.Arrive).Pitch = 0),'Arrival looks straight ahead');
  Check(SameValue(EvaluatePose(S,Result,Result.StartExit+0.5).Yaw,Pi,1E-7) and
    (EvaluatePose(S,Result,Result.StartExit+0.5).Pitch = 0),'Exit looks straight ahead');
  for Mode := pfFrontSprite to pfBackSprite do
  begin
    S.Performance := Mode;
    Quarter := EvaluatePose(S,Result,Result.StartTurn+0.25*S.Timing[tmTurn]).Yaw;
    Half := EvaluatePose(S,Result,Result.StartTurn+0.5*S.Timing[tmTurn]).Yaw;
    TurnAt := EvaluatePose(S,Result,Result.StartClose).Yaw;
    Check((Quarter > 0) and (Quarter < Pi) and SameValue(Half,Pi*0.5,1E-7),
      'Sprite view follows the intermediate angles of a 180-degree turn');
    if Mode = pfFrontSprite then
      Check((Quarter > Half) and (TurnAt = 0),'Front sprite turns toward the cabin')
    else
      Check((Quarter < Half) and SameValue(TurnAt,Pi,1E-7),'Back sprite turns toward the hall');
  end;
  S.ToFloor := S.FromFloor;
  Check(MakeSchedule(S).Arrive = Result.StartTravel,'Same floor skips moving');
end;

procedure CheckPov(const S: TSchedule);
var
  Initial, Recent, Ride, Arrival, ExitFrame: Cardinal;
  I,J,SignPixels: Integer;
begin
  Sprite := False;
  Initial := Render(0);
  SaveFrame('01-closed');
  Check(Initial = Render(0.1),'Starts with doors closed');
  Render(S.StartOpen+0.45);
  SaveFrame('02-opening');
  Check(Initial <> Render(S.StartBoard),'First door opens');
  SaveFrame('03-boarding-start');
  Render(S.StartBoard+1);
  SaveFrame('04-boarding');
  Render(S.StartTurn+0.35);
  SaveFrame('05-turn');
  Ride := Render(S.StartTravel+0.01);
  SaveFrame('06-riding');
  SignPixels := 0;
  for I := 0 to Width*Height-1 do
    if (Pixels[I*4] < 150) and (Pixels[I*4+1] > 190) and (Pixels[I*4+2] > 230) then Inc(SignPixels);
  Check(SignPixels > 12,'The cabin floor indicator is inside the POV framing');
  Check(Ride <> Render(S.Arrive),'Floor indicator updates');
  Render(S.ArrivalOpen+0.40);
  SaveFrame('07-arrival');
  Render(S.StartExit+0.6);
  SaveFrame('08-exiting');
  SetTrack('視線変動X',30);
  SetTrack('視線変動Y',20);
  SetTrack('視線変動周期（秒）',1);
  Arrival := Render(S.ArrivalOpen+0.40);
  ExitFrame := Render(S.StartExit+0.6);
  SetTrack('視線変動X',0);
  SetTrack('視線変動Y',0);
  Check(Arrival = Render(S.ArrivalOpen+0.40),'Arrival ignores automatic gaze');
  Check(ExitFrame = Render(S.StartExit+0.6),'Exit ignores automatic gaze');
  Recent := Render(S.Finish);
  SaveFrame('09-exited');
  Check(Recent = Render(S.Finish+10),'View and door stop after exit');
  Check(Render(0) = Initial,'Backward seek restores first frame');
  Scene.Width := 320;
  Scene.Height := 180;
  for I := 0 to Ord(High(TElevatorEra)) do
    for J := 0 to Ord(High(TElevatorKind)) do
    begin
      SetSelect('年代',I);
      SetSelect('種類',J);
      Render(0.80);
      Render(S.StartTurn+0.35);
      Render(S.StartTravel+0.50);
    end;
  SetSelect('年代',Ord(eeReiwa));
  SetSelect('種類',Ord(ekGlass));
  Render(S.StartTravel+0.50);
  SaveFrame('10-glass');
  SetSelect('種類',Ord(ekStandard));
  for I := 0 to Ord(High(TDoorStyle)) do
  begin
    SetSelect('扉の方式',I);
    Check(Render(0) <> Render(S.StartBoard),'Door override opens at full extent');
  end;
  SetSelect('扉の方式',-1);
  SetCheck('ホール背景を描画',False);
  Render(S.Finish);
  Check(Pixels[(Width*(Height div 2)+Width div 2)*4+3] = 0,'Transparent hall opening');
  SetCheck('ホール背景を描画',True);
  Scene.Width := 0;
  Check(Table^.Func_Proc_Video(@Video) = 0,'Invalid scene size');
  Scene.Width := 640;
  Scene.Height := 360;
end;

procedure CheckSprites(const S: TSchedule);
var
  Before,After: Single;
  Hash: Cardinal;
begin
  Sprite := True;
  SetSelect('演出モード',Ord(pfFrontSprite));
  Render(0);
  Check(HasDoor(False) and not HasDoor(True),'Front sprite: door starts at +Z');
  Render(S.StartBoard);
  Check(not HasDoor(True) and not HasDoor(False),'Front sprite: boarding aperture');
  Hash := Render(S.StartTurn+0.1);
  Check(Render(S.StartTurn+0.3) <> Hash,'Sprite geometry rotates in the middle of the turn');
  Hash := Render(S.StartTravel+0.5);
  Check(not HasDoor(True) and not HasDoor(False),'Front sprite: near door hidden');
  SetTrack('視線変動X',30);
  SetTrack('視線変動Y',20);
  SetTrack('歩行時の上下動',3);
  Check(Render(S.StartTravel+0.5) = Hash,'Front sprite: gaze and bob ignored');
  Render(S.StartExit);
  Before := MinimumZ;
  Render(S.Finish);
  After := MinimumZ;
  Check(SameValue(After-Before,-ExitZ,0.01),'Front sprite: background retreats');
  SetSelect('立ち絵の視点',Ord(vsHallToCab));
  Render(0);
  Check(HasDoor(True),'Front sprite: manual 180-degree view');
  SetSelect('立ち絵の視点',Ord(vsAuto));

  SetSelect('演出モード',Ord(pfBackSprite));
  Render(0);
  Check(HasDoor(True),'Back sprite: door starts at -Z');
  Render(S.StartTravel+0.5);
  Check(HasDoor(False),'Back sprite: visible door after turn');
  Render(S.StartExit);
  Before := MinimumZ;
  Render(S.Finish);
  After := MinimumZ;
  Check(SameValue(After-Before,ExitZ,0.01),'Back sprite: background crosses camera');
  Check(AnchorCount >= 8,'Sprite selection anchors');
  Obj.Flag := 0;
  Render(S.StartTravel+0.5);
  Obj.Flag := 4;
end;

procedure CheckAudio(const S: TSchedule);
  procedure At(T: Double; Expected: Boolean);
  begin
    Obj.SampleIndex := Round(T*Scene.SampleRate);
    SampleChannels := 0;
    AudioHasSound := False;
    Check(Table^.Func_Proc_Audio(@Audio) = 1,'Audio callback');
    Check((SampleChannels = 2) and (AudioHasSound = Expected),'Audio cue at '+FloatToStr(T));
  end;
begin
  Obj.SampleNum := 480;
  Obj.ChannelNum := 2;
  Scene.SampleRate := 48000;
  At(0,False);
  At(S.StartOpen+0.10,True);
  At(S.StartBoard+0.10,False);
  At(S.StartTravel+0.40,True);
  At(S.Arrive+0.12,True);
  At(S.Finish+1,False);
  SetTrack('音量',0);
  At(S.Arrive+0.12,False);
end;

procedure Run;
var
  Required: TRequired;
  Initialize: TInitialize;
  Uninitialize: TUninitialize;
  GetTable: TGetTable;
  Schedule: TSchedule;
begin
  Required := GetProcAddress(Dll,'RequiredVersion');
  Initialize := GetProcAddress(Dll,'InitializePlugin');
  Uninitialize := GetProcAddress(Dll,'UninitializePlugin');
  GetTable := GetProcAddress(Dll,'GetFilterPluginTable');
  Check(Assigned(Required) and Assigned(Initialize) and Assigned(Uninitialize) and Assigned(GetTable),'Exports');
  Check((Required() = 2011600) and (Initialize(2011599) = 0),'Minimum host version');
  Check(Initialize(2011600) = 1,'Initialize host 2.1.16');
  try
    Table := GetTable();
    Check((Table <> nil) and (string(Table^.Name) = 'エレベーター演出') and
      (string(Table^.Label_) = 'SYNC') and (Table^.Flag = 23),'Object registration');
    Check(Pos('SYNC_ElevatorFX',string(Table^.Information)) > 0,'Plugin information');
    Scene.Width := 640;
    Scene.Height := 360;
    Scene.Rate := 30;
    Scene.Scale := 1;
    Obj.Flag := 4;
    Video.Scene := @Scene;
    Video.Object_ := @Obj;
    Video.SetImageData := SetImage;
    Video.SetDefaultAnchor := SetAnchor;
    Video.SetCullingState := SetCulling;
    Video.DrawPoly := DrawPoly;
    Video.GetCameraMode := GetCameraMode;
    Audio.Scene := @Scene;
    Audio.Object_ := @Obj;
    Audio.SetSampleData := SetSamples;
    Video.UserData := Table^.Func_Create(1);
    Check(Video.UserData <> nil,'Userdata');
    try
      Check(PFILTER_ITEM_CHECK(Item('ホール背景を描画','check'))^.Value = 1,'Default hall');
      Schedule := DefaultTiming;
      CheckPov(Schedule);
      CheckSprites(Schedule);
      Check(CameraCalls = 0,'Older host never reads the newer camera API');
      CheckAudio(Schedule);
    finally
      Table^.Func_Destroy(1,Video.UserData);
    end;
  finally
    Uninitialize();
  end;
  Check(Initialize(2011700) = 1,'Initialize host 2.1.17');
  Video.UserData := Table^.Func_Create(2);
  Check(Video.UserData <> nil,'Userdata after reinitialization');
  try
    Render(0);
    Check(CameraCalls = 1,'Newer camera API');
  finally
    Table^.Func_Destroy(2,Video.UserData);
    Uninitialize();
  end;
end;

begin
  try
    Check(ParamCount >= 1,'Usage: ElevatorFX_Verification.exe <AUF2 path> [output directory]');
    OutDir := ParamStr(2);
    if OutDir <> '' then ForceDirectories(OutDir);
    Dll := LoadLibrary(PWideChar(ParamStr(1)));
    if Dll = 0 then RaiseLastOSError;
    Data := TMemoryStream.Create;
    try
      Run;
    finally
      Data.Free;
      FreeLibrary(Dll);
    end;
    Writeln('PASS: AUF2 registration, both camera APIs, 3 modes, 35 presets, timeline, seek and audio');
  except
    on E: Exception do
    begin
      Writeln(E.ClassName,': ',E.Message);
      ExitCode := 1;
    end;
  end;
end.
