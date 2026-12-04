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
  Motion_Gaze in '..\Source\Common\Motion_Gaze.pas',
  ElevatorFX_Mesh in '..\Source\Common\ElevatorFX_Mesh.pas',
  ElevatorFX_Raster in '..\Source\Common\ElevatorFX_Raster.pas';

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
  PHideRule = ^TFILTER_ITEM_HIDE_RULE;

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

function HasDoor(const Pose: TFramePose): Boolean;
var
  Vertex: PVertex;
  DoorDepth: Double;
  I: Integer;
begin
  DoorDepth := DoorZ*Cos(Pose.Yaw)*Pose.ProjectionDepth+Pose.SceneShift;
  Vertex := Data.Memory;
  for I := 0 to Data.Size div SizeOf(TVertexColorNorm)-1 do
  begin
    if (Abs(Vertex^.X) < 4) and (Abs(Vertex^.NZ) > 0.99) and
      (Abs(Vertex^.Z-DoorDepth) < 1.2*Pose.ProjectionDepth) then Exit(True);
    Inc(Vertex);
  end;
  Result := False;
end;


function DefaultTiming: TSchedule;
var
  S: TFxSettings;
  SameFloor: TSchedule;
  Pose: TFramePose;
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
  S.GazeX := 30;
  S.GazeY := 20;
  S.GazePeriod := 1;
  Pose := EvaluatePose(S,Result,Result.StartClose+0.1);
  Check(SameValue(Pose.Yaw,Pi,1E-7) and (Pose.Pitch = 0),
    'POV keeps a level heading while the doors close');
  Pose := EvaluatePose(S,Result,Result.EndClose+0.4);
  Check(Pose.Pitch > 0,'POV looks up after the doors close');
  S.GazeX := 0;
  S.GazeY := 0;
  Check(SameValue(EvaluatePose(S,Result,Result.Finish+50).DoorOpen,1.0,1E-7),'Door stays open');
  Check(SameValue(EvaluatePose(S,Result,Result.Arrive).Yaw,Pi,1E-7) and
    (EvaluatePose(S,Result,Result.Arrive).Pitch = 0),'Arrival looks straight ahead');
  Check(SameValue(EvaluatePose(S,Result,Result.StartExit+0.5).Yaw,Pi,1E-7) and
    (EvaluatePose(S,Result,Result.StartExit+0.5).Pitch = 0),'Exit looks straight ahead');
  S.ToFloor := S.FromFloor;
  Pose := EvaluatePose(S,Result,Result.Arrive-0.001);
  Check(Pose.Landing = lsDeparture,'Departure landing remains active until arrival');
  Check(EvaluatePose(S,Result,Result.Arrive).Landing = lsArrival,'Arrival landing is ready before doors open');
  SameFloor := MakeSchedule(S);
  Check(SameFloor.Arrive = Result.StartTravel,'Same floor skips moving');
  Check(EvaluatePose(S,SameFloor,SameFloor.Arrive).Landing = lsArrival,
    'Same floor uses the arrival landing after closing');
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
  Ride := Render(S.StartTravel+0.45);
  SaveFrame('06-riding');
  SignPixels := 0;
  for I := 0 to Width*Height-1 do
    if (Pixels[I*4] < 150) and (Pixels[I*4+1] > 190) and (Pixels[I*4+2] > 230) then Inc(SignPixels);
  Check(SignPixels > 12,'The cabin floor indicator is inside the POV framing');
  Check(Ride <> Render(S.Arrive),'Arrival changes floor and framing');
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

procedure CaptureSpriteView(Raster: TPovRaster; const Name: string);
var
  Camera: TFramePose;
  Source: PVertex;
  Vertices: TFaceVertices;
  A,B,C,Normal: TVec3;
  I, Opaque: Integer;
begin
  // ホスト標準カメラの透視で、AUF2 が送出した実際の頂点を画像化する。
  Camera := Default(TFramePose);
  Camera.CameraZ := -SpriteCameraDistance;
  Check(Raster.BeginFrame(Scene.Width,Scene.Height,Camera,False,
    SpriteCameraDistance*Scene.Width/1920),'Sprite test perspective');
  Source := Data.Memory;
  for I := 1 to Data.Size div SizeOf(Vertices) do
  begin
    Move(Source^,Vertices,SizeOf(Vertices));
    A := Vec(Vertices[0].X,Vertices[0].Y,Vertices[0].Z);
    B := Vec(Vertices[1].X,Vertices[1].Y,Vertices[1].Z);
    C := Vec(Vertices[2].X,Vertices[2].Y,Vertices[2].Z);
    Normal := Cross(Subtract(C,A),Subtract(B,A));
    Vertices[0].NX := Normal.X;
    Vertices[0].NY := Normal.Y;
    Vertices[0].NZ := Normal.Z;
    Raster.Draw(Vertices);
    Inc(Source,3);
  end;
  Width := Scene.Width;
  Height := Scene.Height;
  SetLength(Pixels,Width*Height*SizeOf(TPIXEL_RGBA));
  Move(Raster.Finish^,Pixels[0],Length(Pixels));
  Opaque := 0;
  for I := 0 to Width*Height-1 do
    if Pixels[I*4+3] = 255 then Inc(Opaque);
  Check(Opaque >= Width*Height*0.995,'Sprite scene has complete coverage in '+Name);
  SaveFrame(Name);
end;

procedure CheckBackSprite;
var
  Settings: TFxSettings;
  S: TSchedule;
  Pose: TFramePose;
  Stage: TTiming;
  Hash: Cardinal;
  Raster: TPovRaster;

  procedure At(Clock: Double);
  begin
    Pose := EvaluatePose(Settings,S,Clock);
    Render(Clock);
  end;

  function EyeDistance: Double;
  begin
    Result := (SpriteCameraDistance+Pose.SceneShift)/Pose.ProjectionDepth;
  end;

  procedure Capture(const Name: string; Clock: Double);
  begin
    At(Clock);
    CaptureSpriteView(Raster,Name);
  end;

begin
  Settings := Default(TFxSettings);
  Settings.Performance := pfBackSprite;
  Settings.FromFloor := 1;
  Settings.ToFloor := 6;
  for Stage := Low(TTiming) to High(TTiming) do Settings.Timing[Stage] := TRACK_TIMING[Stage].Initial;
  S := MakeSchedule(Settings);
  Sprite := True;
  SetSelect('視点',Ord(pfBackSprite));
  At(0);
  Check((Pose.Yaw = 0) and HasDoor(Pose) and SameValue(EyeDistance,BackHallEntryDistance,1E-7),
    'Back sprite begins in the hall facing the cabin');
  At(S.StartBoard);
  Check((Pose.DoorOpen = 1) and SameValue(EyeDistance,BackHallEntryDistance,1E-7),
    'Back sprite waits until the doors are open');
  At(S.StartBoard+(S.EndBoard-S.StartBoard)*0.5);
  Check((Pose.Yaw = 0) and (EyeDistance < BackHallEntryDistance) and (EyeDistance > SpriteCabinEyeDistance),
    'Back sprite advances into the cabin with a fixed heading');
  At(S.StartTurn);
  Check((Pose.SceneShift = 0) and (Pose.Yaw = 0) and (Pose.DoorOpen = 1) and (EyeDistance < -DoorZ),
    'Back sprite is fully inside before turning');
  At((S.StartTurn+S.EndTurn)*0.5);
  Check(SameValue(Pose.Yaw,Pi*0.5,1E-7) and (Pose.SceneShift = 0) and (Pose.DoorOpen = 1),
    'Back sprite turns through the intermediate angle inside the cabin');
  At(S.StartClose);
  Check(SameValue(Pose.Yaw,Pi,1E-7) and (Pose.DoorOpen = 1),
    'Turning finishes before the doors start to close');
  At(S.StartTravel);
  Check((Pose.DoorOpen = 0) and HasDoor(Pose) and (Pose.CabinOffsetY = 0),
    'The back sprite faces the closed door at departure');
  At(S.StartTravel+0.20);
  Check(Pose.CabinOffsetY < -3,'Cabin rises briefly at departure');
  At((S.StartTravel+S.Arrive)*0.5);
  Check(Pose.CabinOffsetY = 0,'No repeating cabin shake during travel');
  At(S.Arrive-0.20);
  Check(Pose.CabinOffsetY > 2,'Cabin settles before arriving');
  At(S.StartExit);
  Check((Pose.DoorOpen = 1) and SameValue(EyeDistance,SpriteCabinEyeDistance,1E-7),
    'Back sprite waits inside until the arrival door is open');
  At(S.StartExit+(S.Finish-S.StartExit)*0.65);
  Check(SameValue(Pose.Yaw,Pi,1E-7) and (EyeDistance < DoorZ) and (EyeDistance > -BackHallExitDistance),
    'Back sprite advances through the doorway without changing direction');
  At(S.Finish);
  Check((Pose.DoorOpen = 1) and SameValue(EyeDistance,-BackHallExitDistance,1E-7),
    'Back sprite reaches the destination hall and leaves the door open');
  Hash := Render(S.StartTravel+0.5);
  SetTrack('視線変動X',30);
  SetTrack('視線変動Y',20);
  SetTrack('歩行時の上下動',3);
  Check(Render(S.StartTravel+0.5) = Hash,'Sprite ignores automatic gaze and walking bob');
  Check(AnchorCount >= 8,'Sprite selection anchors');
  Obj.Flag := 0;
  Render(S.StartTravel+0.5);
  Obj.Flag := 4;

  Raster := TPovRaster.Create;
  try
    Capture('Back-01-wait',0);
    Capture('Back-02-opening',S.StartOpen+0.4);
    Capture('Back-03-boarding',S.StartBoard+1.1);
    Capture('Back-04-inside',S.EndBoard);
    Capture('Back-05-turn',S.StartTurn+0.35);
    Capture('Back-06-closing',S.StartClose+0.45);
    Capture('Back-07-riding',S.StartTravel+0.7);
    Capture('Back-08-opening',S.ArrivalOpen+0.45);
    Capture('Back-09-in-hall',S.Finish);
  finally
    Raster.Free;
  end;
end;


procedure CheckFrontSprite;
var
  Settings: TFxSettings;
  S: TSchedule;
  Stage: TTiming;
  Pose: TFramePose;
  Hash: Cardinal;
  Raster: TPovRaster;

  procedure At(Clock: Double);
  begin
    Pose := EvaluatePose(Settings,S,Clock);
    Render(Clock);
  end;

  procedure Capture(const Name: string; Clock: Double);
  begin
    At(Clock);
    CaptureSpriteView(Raster,Name);
  end;

begin
  Settings := Default(TFxSettings);
  Settings.Performance := pfFrontSprite;
  Settings.FromFloor := 1;
  Settings.ToFloor := 6;
  for Stage := Low(TTiming) to High(TTiming) do Settings.Timing[Stage] := TRACK_TIMING[Stage].Initial;
  S := MakeSchedule(Settings);
  Sprite := True;
  SetSelect('視点',Ord(pfFrontSprite));
  At(0);
  Check(SameValue(Pose.Yaw,Pi,1E-7) and HasDoor(Pose) and
    (SpriteCameraDistance/Pose.ProjectionDepth < -DoorZ),'Front sprite starts inside, facing the door');
  Hash := Render(S.StartBoard+0.05);
  Check(Render(S.EndBoard-0.05) = Hash,'Front sprite boarding view stays fixed');
  At(S.StartTurn);
  Check((Pose.DoorOpen = 1) and (S.StartTurn = S.EndBoard) and (S.EndTurn = S.StartClose),
    'Front sprite turns only after boarding and before closing');
  At((S.StartTurn+S.EndTurn)*0.5);
  Check(SameValue(Pose.Yaw,Pi*0.5,1E-7) and (Pose.DoorOpen = 1),
    'Front sprite passes through the intermediate angle with the doors open');
  At(S.EndTurn);
  Check((Pose.SceneShift = 0) and (Pose.Yaw = 0) and Pose.FrontCabinOnly and not HasDoor(Pose),
    'Front sprite stays at the cabin origin with the doorway behind the view');
  Hash := Render(S.StartClose+0.1);
  Check(Render(S.StartClose+0.6) = Hash,'Closing behind the front sprite is invisible');
  At(S.StartTravel+1);
  Check((Pose.DoorOpen = 0) and not HasDoor(Pose),'Front sprite travels with the door closed off-screen');
  Hash := Render(S.ArrivalOpen+0.2);
  Check(Render(S.ArrivalOpen+0.7) = Hash,'Reopening behind the front sprite is invisible');
  At(S.StartExit);
  Check((Pose.SceneShift = 0) and not Pose.FrontCabinOnly,
    'Front sprite begins leaving at the same cabin framing');
  At(S.StartExit+0.02);
  Check((Pose.SceneShift > 0) and (Pose.SceneShift < 4),'Front sprite has no cut at exit start');
  At((S.StartExit+S.Finish)*0.5);
  Check((Pose.Yaw = 0) and SameValue(Pose.SceneShift,HallRetreat*0.5,1E-7),
    'Front sprite continuously retreats into the hall');
  At(S.Finish);
  Check((Pose.Yaw = 0) and (Pose.DoorOpen = 1) and (Pose.ProjectionDepth = 1) and
    SameValue(Pose.SceneShift,HallRetreat,1E-7),'Front sprite reaches the hall without turning again');

  Raster := TPovRaster.Create;
  try
    Capture('Front-01-closed',0);
    Capture('Front-02-opening',S.StartOpen+0.4);
    Capture('Front-03-boarding',S.StartBoard+1.5);
    Capture('Front-04-turn-early',S.StartTurn+0.16);
    Capture('Front-05-turn-half',S.StartTurn+0.35);
    Capture('Front-06-turn-late',S.StartTurn+0.55);
    Capture('Front-07-riding',S.StartTravel+0.7);
    Capture('Front-08-exiting',S.StartExit+1.35);
    Capture('Front-09-in-hall',S.Finish);
  finally
    Raster.Free;
  end;
end;

procedure CheckAddedKinds(const S: TSchedule);
const
  ViewNames: array[TPerformance] of string = ('POV','Front','Back');
var
  Kind: TElevatorKind;
  View: TPerformance;
  Raster: TPovRaster;
  Prefix: string;
  Closed: Cardinal;
  Choices: PFILTER_ITEM_SELECT;

  procedure Capture(const Name: string; Clock: Double);
  var
    I, Opaque: Integer;
  begin
    Render(Clock);
    if Sprite then
      CaptureSpriteView(Raster,Prefix+Name)
    else
    begin
      Opaque := 0;
      for I := 0 to Width*Height-1 do
        if Pixels[I*4+3] = 255 then Inc(Opaque);
      Check(Opaque >= Width*Height*0.995,'POV scene has complete coverage in '+Prefix+Name);
      SaveFrame(Prefix+Name);
    end;
  end;

begin
  Choices := PFILTER_ITEM_SELECT(Item('種類','select'));
  Raster := TPovRaster.Create;
  try
    for Kind := ekHome to High(TElevatorKind) do
    begin
      Check((string((Choices^.List+Ord(Kind))^.Name) = string(KIND_NAMES[Kind])) and
        ((Choices^.List+Ord(Kind))^.Value = Ord(Kind)),'Kind selection');
      SetSelect('種類',Ord(Kind));
      for View := Low(TPerformance) to High(TPerformance) do
      begin
        SetSelect('視点',Ord(View));
        Sprite := View <> pfFirstPerson;
        Prefix := Format('%d-%s-',[Ord(Kind),ViewNames[View]]);
        Closed := Render(0);
        Capture('01-closed',0);
        Capture('02-boarding',(S.StartBoard+S.EndBoard)*0.5);
        Capture('03-turn',(S.StartTurn+S.EndTurn)*0.5);
        Capture('04-riding',S.StartTravel+0.75);
        Capture('05-exiting',(S.StartExit+S.Finish)*0.5);
        Check(Render(0) = Closed,'Backward seek for '+Prefix);
      end;
    end;
  finally
    Raster.Free;
  end;
  SetSelect('種類',Ord(ekStandard));
end;

procedure CheckGlassVista(const S: TSchedule);
var
  Raster: TPovRaster;
  BeforeMotion: TBytes;
  I, Changed: Integer;
  Arrived: Cardinal;

  function DoorHasGlazing: Boolean;
  var
    Vertex: PVertex;
    J: Integer;
    DoorDepth: Double;
  begin
    Render(S.StartTravel+0.7);
    DoorDepth := -DoorZ*SpriteCameraDistance/SpriteCabinEyeDistance;
    Vertex := Data.Memory;
    for J := 0 to Data.Size div SizeOf(TVertexColorNorm)-1 do
    begin
      if (Vertex^.A < 1) and (Abs(Vertex^.X) < 320) and
        (Abs(Vertex^.Z-DoorDepth) < 45) then Exit(True);
      Inc(Vertex);
    end;
    Result := False;
  end;

  procedure Capture(const Name: string; Clock: Double);
  begin
    Render(Clock);
    CaptureSpriteView(Raster,Name);
  end;

begin
  Sprite := True;
  SetSelect('種類',Ord(ekGlass));
  SetSelect('視点',Ord(pfBackSprite));
  Check(not DoorHasGlazing,'Panoramic elevator has opaque doors by default');
  SetSelect('扉の方式',Ord(dsGlass));
  Check(DoorHasGlazing,'Glass doors remain selectable as an override');
  SetSelect('扉の方式',-1);

  SetSelect('視点',Ord(pfFrontSprite));
  SetTrack('乗車階',1);
  SetTrack('目的階',2);
  Raster := TPovRaster.Create;
  try
    Capture('Glass-up-01',S.StartTravel+0.75);
    BeforeMotion := Copy(Pixels);
    Capture('Glass-up-02',S.StartTravel+1.20);
    Capture('Glass-up-03',S.StartTravel+1.65);
    Changed := 0;
    for I := 0 to Width*Height-1 do
      if Abs(Integer(Pixels[I*4])-BeforeMotion[I*4]) > 12 then Inc(Changed);
    Check(Changed > Width*Height div 250,'Passing floors are visible through the cabin glass');
    Arrived := Render(S.Arrive+0.01);
    Check(Render(S.ArrivalOpen-0.01) = Arrived,'Window scenery stops on arrival');

    SetTrack('乗車階',2);
    SetTrack('目的階',1);
    Capture('Glass-down-01',S.StartTravel+0.75);
    Capture('Glass-down-02',S.StartTravel+1.20);
    Capture('Glass-down-03',S.StartTravel+1.65);
  finally
    Raster.Free;
  end;
  SetTrack('乗車階',1);
  SetTrack('目的階',6);
  SetSelect('種類',Ord(ekStandard));
  SetSelect('視点',Ord(pfBackSprite));
end;

procedure CheckHallBackgrounds(const S: TSchedule);
var
  Kind: TElevatorKind;
  View: TPerformance;
  Stage: TLandingStage;
  Variant: THallVariant;
  Names: array[TLandingStage] of string;
  Choices: PFILTER_ITEM_SELECT;
  Rule: PHideRule;
  Entry: PEntry;
  Before, After, HiddenBefore, HiddenAfter: Cardinal;
  Suffix: string;
begin
  for Kind := Low(TElevatorKind) to High(TElevatorKind) do
  begin
    Suffix := '';
    if Kind <> ekStandard then Suffix := '（'+KIND_NAMES[Kind]+'）';
    Names[lsDeparture] := 'フロア前'+Suffix;
    Names[lsArrival] := 'フロア後'+Suffix;
    for Stage := Low(TLandingStage) to High(TLandingStage) do
    begin
      Choices := Item(Names[Stage],'select');
      Check(Choices^.Value = Ord(hvFirst),'Default for '+Names[Stage]);
      for Variant := Low(THallVariant) to High(THallVariant) do
        with (Choices^.List+Ord(Variant))^ do
          Check((string(Name) = string(HALL_NAMES[Kind,Variant])) and (Value = Ord(Variant)),
            'Landing option for '+Names[Stage]);
      Check((Choices^.List+Ord(High(THallVariant))+1)^.Name = nil,'Landing list terminator');
      Entry := PEntry(Table^.Items);
      Rule := nil;
      while Entry^ <> nil do
      begin
        if (string(PItemHeader(Entry^)^.Kind) = 'hiderule') and
          (string(PItemHeader(Entry^)^.Name) = Names[Stage]) then
        begin
          Rule := Entry^;
          Break;
        end;
        Inc(Entry);
      end;
      Check((Rule <> nil) and (string(Rule^.ConditionName) = '種類') and
        (Rule^.ConditionOperator = 1) and (Rule^.ConditionValue = Ord(Kind)),
        'Landing is shown only for its elevator kind');
    end;

    SetSelect('種類',Ord(Kind));
    for View := Low(TPerformance) to High(TPerformance) do
    begin
      SetSelect('視点',Ord(View));
      Sprite := View <> pfFirstPerson;
      Before := Render(S.StartBoard);
      if not Sprite then SaveFrame(Format('Hall-%d-A',[Ord(Kind)]));
      After := Render(S.Finish);
      SetSelect(Names[lsArrival],Ord(hvSecond));
      Check(Render(S.StartBoard) = Before,'Arrival selection leaves departure unchanged');
      Check(Render(S.Finish) <> After,'Arrival selection changes the hall');
      if not Sprite then SaveFrame(Format('Hall-%d-B',[Ord(Kind)]));
      Check(Render(S.StartBoard) = Before,'Reverse seek restores departure');
      After := Render(S.Finish);
      SetSelect(Names[lsDeparture],Ord(hvSecond));
      Check(Render(S.Finish) = After,'Departure selection leaves arrival unchanged');
      Check(Render(S.StartBoard) <> Before,'Departure selection changes the hall');
      SetSelect(Names[lsDeparture],-1);
      Check(Render(S.StartBoard) = Before,'Invalid landing value falls back to the first option');
      SetSelect(Names[lsDeparture],Ord(hvFirst));
      SetSelect(Names[lsArrival],Ord(hvFirst));
    end;
  end;
  SetSelect('種類',Ord(ekStandard));
  SetSelect('視点',Ord(pfFirstPerson));
  Sprite := False;
  SetCheck('ホール背景を描画',False);
  HiddenBefore := Render(S.StartBoard);
  HiddenAfter := Render(S.Finish);
  SetSelect('フロア前',Ord(hvSecond));
  SetSelect('フロア後',Ord(hvSecond));
  Check(Render(S.StartBoard) = HiddenBefore,'Departure hall respects transparency');
  Check(Render(S.Finish) = HiddenAfter,'Arrival hall respects transparency');
  SetSelect('フロア前',Ord(hvFirst));
  SetSelect('フロア後',Ord(hvFirst));
  SetCheck('ホール背景を描画',True);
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
  At(S.StartClose+0.40,True);
  At(S.StartTravel+0.40,True);
  At(S.Arrive+0.12,True);
  At(S.Finish+1,False);
  // 同じ階では走行音と到着音が鳴らないため、閉扉後の成分を単独で検査できる。
  SetTrack('乗車階',1);
  SetTrack('目的階',1);
  At(S.EndClose+0.020,False);
  SetTrack('目的階',6);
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
  ViewItem: PFILTER_ITEM_SELECT;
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
    ViewItem := PFILTER_ITEM_SELECT(Item('視点','select'));
    Check(ViewItem^.Value = Ord(pfFirstPerson),'Default viewpoint');
    with ViewItem^.List^ do
      Check((string(Name) = '一人称') and (Value = Ord(pfFirstPerson)),'First-person selection');
    with (ViewItem^.List + 1)^ do
      Check((string(Name) = '正面') and (Value = Ord(pfFrontSprite)),'Front selection');
    with (ViewItem^.List + 2)^ do
      Check((string(Name) = '背面') and (Value = Ord(pfBackSprite)),'Back selection');
    Check((ViewItem^.List + 3)^.Name = nil,'Viewpoint list terminator');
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
      CheckFrontSprite;
      CheckBackSprite;
      CheckAddedKinds(Schedule);
      CheckGlassVista(Schedule);
      CheckHallBackgrounds(Schedule);
      Check(CameraCalls = 0,'Older host never reads the newer camera API');
      SetSelect('視点',Ord(pfFirstPerson));
      CheckAudio(Schedule);
      SetSelect('視点',Ord(pfBackSprite));
      Sprite := True;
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
    Writeln(Format('PASS: AUF2 registration, both camera APIs, 3 viewpoints, %d presets, 16 halls, timeline, seek and audio',
      [(Ord(High(TElevatorEra))+1)*(Ord(High(TElevatorKind))+1)]));
  except
    on E: Exception do
    begin
      Writeln(E.ClassName,': ',E.Message);
      ExitCode := 1;
    end;
  end;
end.
