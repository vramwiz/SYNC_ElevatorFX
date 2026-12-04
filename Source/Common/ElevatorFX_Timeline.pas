unit ElevatorFX_Timeline;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// オブジェクト先頭からの時刻で映像と音声を同じ進行に揃える。

interface

uses ElevatorFX_Settings, Motion_Gaze;

type
  TSchedule = record
    FromIndex, ToIndex, Direction: Integer;
    StartOpen, StartBoard, EndBoard, StartTurn, EndTurn, StartClose, EndClose, StartTravel,
      Arrive, ArrivalOpen, StartExit, Finish: Double;
  end;

  TFramePose = record
    FloorIndex, Direction: Integer;
    Landing: TLandingStage;
    FloorPosition, DoorOpen, CabinOffsetY: Double;
    CameraX, CameraY, CameraZ, Yaw, Pitch, SceneShift, ProjectionDepth: Double;
    FrontCabinOnly: Boolean;
  end;

const
  UnitsPerMeter = 400;
  CabinFloor = 415;
  CabinCeiling = -610;
  DoorZ = -465;
  BoardZ = -1460;
  ExitZ = -1540;
  HallRetreat = 1320;
  BackHallEntryDistance = 1040;
  BackHallExitDistance = 1280;
  SpriteCameraDistance = 1024;
  SpriteCabinEyeDistance = 396;

function Ease(Value: Double): Double;
// FloorIndex は0階を除いた連続階。0は地上1階。
function FloorLabel(Index: Integer): string;
function MakeSchedule(const Settings: TFxSettings): TSchedule;
// ホストに依存せず、任意の時刻の階・扉・カメラを評価する。
function EvaluatePose(const Settings: TFxSettings; const Schedule: TSchedule;
  Clock: Double): TFramePose;

implementation

uses System.Math, System.SysUtils;

function Ease(Value: Double): Double;
begin
  Value := EnsureRange(Value, 0.0, 1.0);
  Result := Value*Value*(3-2*Value);
end;

function FloorIndex(Floor: Integer): Integer;
begin
  if Floor < 0 then Result := Floor
  else Result := Max(0, Floor-1);
end;

function FloorLabel(Index: Integer): string;
begin
  if Index < 0 then Result := 'B' + IntToStr(-Index)
  else Result := IntToStr(Index + 1) + 'F';
end;

function MakeSchedule(const Settings: TFxSettings): TSchedule;
begin
  Result.FromIndex := FloorIndex(Settings.FromFloor);
  Result.ToIndex := FloorIndex(Settings.ToFloor);
  Result.Direction := Sign(Result.ToIndex-Result.FromIndex);
  Result.StartOpen := Settings.Timing[tmWait];
  Result.StartBoard := Result.StartOpen+Settings.Timing[tmOpen];
  Result.EndBoard := Result.StartBoard+Settings.Timing[tmBoard];
  Result.StartTurn := Result.EndBoard;
  Result.EndTurn := Result.StartTurn+Settings.Timing[tmTurn];
  Result.StartClose := Result.EndTurn;
  Result.EndClose := Result.StartClose+Settings.Timing[tmClose];
  Result.StartTravel := Result.EndClose;
  Result.Arrive := Result.StartTravel;
  if Result.Direction <> 0 then
    Result.Arrive := Result.Arrive+Settings.Timing[tmTravel];
  Result.ArrivalOpen := Result.Arrive+Settings.Timing[tmArrival];
  Result.StartExit := Result.ArrivalOpen+Settings.Timing[tmOpen];
  Result.Finish := Result.StartExit+Settings.Timing[tmExit];
end;

function Progress(Clock, StartAt, EndAt: Double): Double;
begin
  if Clock < StartAt then Exit(0);
  if Clock >= EndAt then Exit(1);
  Result := Ease((Clock-StartAt)/(EndAt-StartAt));
end;

function WalkProgress(Clock, StartAt, EndAt: Double): Double;
const
  Ramp = 0.16;
var
  T, Edge, Value: Double;
begin
  if Clock < StartAt then Exit(0);
  if Clock >= EndAt then Exit(1);
  T := (Clock-StartAt)/(EndAt-StartAt);
  if (T >= Ramp) and (T <= 1-Ramp) then Exit((T-0.5*Ramp)/(1-Ramp));
  // SYNC_Escalator と同じ滑らかな加減速を両端に使い、中間は定速で歩く。
  Edge := Min(T,1-T)/Ramp;
  Value := Ramp*Edge*Edge*Edge*(1-0.5*Edge)/(1-Ramp);
  if T < Ramp then Result := Value
  else Result := 1-Value;
end;

procedure WalkOffset(var Pose: TFramePose; Distance, Total, Amount: Double);
var
  Phase, Weight: Double;
begin
  // SYNC_Escalator の歩幅に合わせた周期と両端の減衰を使用する。
  Phase := 2*Pi*Distance/(0.70*UnitsPerMeter);
  Weight := Amount*Ease(Distance/(0.52*UnitsPerMeter))*Ease((Total-Distance)/(0.55*UnitsPerMeter));
  Pose.CameraY := Pose.CameraY-Weight*(3.2*Sin(Phase)-0.5*Cos(2*Phase))*4;
  Pose.CameraX := Weight*Sin(Phase*0.5)*5;
end;

function CabinTravelCue(const Schedule: TSchedule; Clock: Double): Double;

  function Pulse(T: Double): Double;
  begin
    if (T <= 0) or (T >= 1) then Exit(0);
    Result := Sqr(4*T*(1-T));
  end;

var
  Duration: Double;
begin
  Duration := Min(0.46,(Schedule.Arrive-Schedule.StartTravel)*0.5);
  if Duration <= 0 then Exit(0);
  // 発進と制動の区間にだけかごがわずかに動く。走行中は揺れを繰り返さない。
  Result := -Schedule.Direction*(12*Pulse((Clock-Schedule.StartTravel)/Duration)-
    8*Pulse((Schedule.Arrive-Clock)/Duration));
end;


function EvaluatePose(const Settings: TFxSettings; const Schedule: TSchedule;
  Clock: Double): TFramePose;
var
  Steps: Integer;
  Travelled, Distance, BoardProgress, ExitProgress, TurnProgress, AimWeight: Double;
  Gaze: TGazeOffset;
begin
  Result := Default(TFramePose);
  Result.ProjectionDepth := 1;
  Result.FloorIndex := Schedule.FromIndex;
  Result.FloorPosition := Schedule.FromIndex;
  if Clock >= Schedule.Arrive then
  begin
    Result.Landing := lsArrival;
    Result.FloorIndex := Schedule.ToIndex;
    Result.FloorPosition := Schedule.ToIndex;
  end
  else if Clock >= Schedule.StartTravel then
  begin
    Steps := Abs(Schedule.ToIndex-Schedule.FromIndex);
    Travelled := Steps*Progress(Clock,Schedule.StartTravel,Schedule.Arrive);
    Result.FloorIndex := Schedule.FromIndex+Schedule.Direction*Min(Steps-1,Trunc(Travelled));
    Result.FloorPosition := Schedule.FromIndex+Schedule.Direction*Travelled;
    Result.Direction := Schedule.Direction;
  end;

  if Clock < Schedule.StartClose then
    Result.DoorOpen := Progress(Clock,Schedule.StartOpen,Schedule.StartBoard)
  else if Clock < Schedule.ArrivalOpen then
    Result.DoorOpen := 1-Progress(Clock,Schedule.StartClose,Schedule.EndClose)
  else
    Result.DoorOpen := Progress(Clock,Schedule.ArrivalOpen,Schedule.StartExit);

  TurnProgress := Progress(Clock,Schedule.StartTurn,Schedule.EndTurn);
  if Settings.Performance <> pfFirstPerson then
  begin
    if Settings.Performance = pfFrontSprite then
    begin
      Result.Yaw := Pi*(1-TurnProgress);
      // 乗車中の位置と画角は固定。降車では同じ向きのままホール側へ引く。
      ExitProgress := Progress(Clock,Schedule.StartExit,Schedule.Finish);
      Result.FrontCabinOnly := (Clock >= Schedule.EndTurn) and (Clock < Schedule.StartExit);
      Result.SceneShift := HallRetreat*ExitProgress;
      Result.ProjectionDepth := 1+(SpriteCameraDistance/SpriteCabinEyeDistance-1)*(1-ExitProgress);
    end
    else
    begin
      BoardProgress := WalkProgress(Clock,Schedule.StartBoard,Schedule.EndBoard);
      ExitProgress := WalkProgress(Clock,Schedule.StartExit,Schedule.Finish);
      Result.Yaw := Pi*TurnProgress;
      Result.ProjectionDepth := SpriteCameraDistance/SpriteCabinEyeDistance;
      // 画角を保ち、開扉後の進入と降車には奥行き方向の移動だけを使う。
      // 乗車後はかご中央の Z=0 を基準に、かごの内側で向きを変える。
      Result.SceneShift := Result.ProjectionDepth*
        ((BackHallEntryDistance-SpriteCabinEyeDistance)*(1-BoardProgress)-
         (BackHallExitDistance+SpriteCabinEyeDistance)*ExitProgress);
    end;
    if Result.Direction <> 0 then Result.CabinOffsetY := CabinTravelCue(Schedule,Clock);
    Exit;
  end;


  Result.CameraY := CabinFloor-Settings.EyeHeight*UnitsPerMeter;
  Result.CameraZ := BoardZ;
  if Clock >= Schedule.StartBoard then
  begin
    Distance := -BoardZ*WalkProgress(Clock,Schedule.StartBoard,Schedule.EndBoard);
    Result.CameraZ := BoardZ+Distance;
    WalkOffset(Result,Distance,-BoardZ,Settings.WalkingBob);
  end;
  Result.Yaw := Pi*TurnProgress;
  if Clock >= Schedule.StartExit then
  begin
    ExitProgress := WalkProgress(Clock,Schedule.StartExit,Schedule.Finish);
    Result.CameraZ := ExitZ*ExitProgress;
    WalkOffset(Result,-Result.CameraZ,-ExitZ,Settings.WalkingBob);
  end;
  if (Clock < Schedule.EndClose) or (Clock >= Schedule.Arrive) then Exit;
  // 閉扉までは水平を保つ。閉扉後に表示へ視線を上げ、到着前に正面へ戻す。
  AimWeight := Progress(Clock,Schedule.EndClose,Schedule.EndClose+0.32)*
    (1-Progress(Clock,Max(Schedule.EndClose,Schedule.Arrive-0.45),Schedule.Arrive));
  Gaze := EvaluateGaze(Clock,Settings.GazePeriod,Settings.GazeX,Settings.GazeY);
  Result.Yaw := Result.Yaw+DegToRad(Gaze.Yaw*AimWeight);
  Result.Pitch := DegToRad((12+Gaze.Pitch)*AimWeight);
end;

end.
