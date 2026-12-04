unit ElevatorFX_Timeline;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// オブジェクト先頭からの時刻で映像と音声を同じ進行に揃える。

interface

uses ElevatorFX_Settings, Motion_Gaze;

type
  TSchedule = record
    FromIndex, ToIndex, Direction: Integer;
    StartOpen, StartBoard, StartTurn, StartClose, StartTravel,
      Arrive, ArrivalOpen, StartExit, Finish: Double;
  end;

  TFramePose = record
    FloorIndex, Direction: Integer;
    FloorPosition, DoorOpen: Double;
    HideNearDoor: Boolean;
    CameraX, CameraY, CameraZ, Yaw, Pitch, SceneShift: Double;
  end;

const
  UnitsPerMeter = 400;
  CabinFloor = 415;
  CabinCeiling = -610;
  DoorZ = -465;
  BoardZ = -1460;
  ExitZ = -1540;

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
  Result.StartTurn := Result.StartBoard+Settings.Timing[tmBoard];
  Result.StartClose := Result.StartTurn+Settings.Timing[tmTurn];
  Result.StartTravel := Result.StartClose+Settings.Timing[tmClose];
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

function EvaluatePose(const Settings: TFxSettings; const Schedule: TSchedule;
  Clock: Double): TFramePose;
var
  Steps: Integer;
  Travelled, Distance, ExitProgress, TurnProgress, AimWeight: Double;
  Gaze: TGazeOffset;
begin
  Result := Default(TFramePose);
  Result.FloorIndex := Schedule.FromIndex;
  Result.FloorPosition := Schedule.FromIndex;
  if Clock >= Schedule.Arrive then
  begin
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
    Result.DoorOpen := 1-Progress(Clock,Schedule.StartClose,Schedule.StartTravel)
  else
    Result.DoorOpen := Progress(Clock,Schedule.ArrivalOpen,Schedule.StartExit);

  if Settings.Performance <> pfFirstPerson then
  begin
    ExitProgress := Progress(Clock,Schedule.StartExit,Schedule.Finish);
    TurnProgress := Progress(Clock,Schedule.StartTurn,Schedule.StartClose);
    // かご中央を中心に、前後の構図をなめらかにつなぐ。
    case Settings.View of
      vsCabToHall: Result.Yaw := Pi;
      vsHallToCab: Result.Yaw := 0;
      vsAuto:
        if Settings.Performance = pfFrontSprite then Result.Yaw := Pi*(1-TurnProgress)
        else Result.Yaw := Pi*TurnProgress;
    end;
    Result.HideNearDoor := (Settings.Performance = pfFrontSprite) and (Result.Yaw = 0) and
      (Clock >= Schedule.StartClose);
    if Settings.Performance = pfFrontSprite then Result.SceneShift := -ExitZ*ExitProgress
    else Result.SceneShift := ExitZ*ExitProgress;
    Exit;
  end;

  Result.CameraY := CabinFloor-Settings.EyeHeight*UnitsPerMeter;
  Result.CameraZ := BoardZ;
  if Clock >= Schedule.StartBoard then
  begin
    Distance := -BoardZ*WalkProgress(Clock,Schedule.StartBoard,Schedule.StartTurn);
    Result.CameraZ := BoardZ+Distance;
    WalkOffset(Result,Distance,-BoardZ,Settings.WalkingBob);
  end;
  TurnProgress := Progress(Clock,Schedule.StartTurn,Schedule.StartClose);
  Result.Yaw := Pi*TurnProgress;
  if Clock >= Schedule.StartExit then
  begin
    ExitProgress := WalkProgress(Clock,Schedule.StartExit,Schedule.Finish);
    Result.CameraZ := ExitZ*ExitProgress;
    WalkOffset(Result,-Result.CameraZ,-ExitZ,Settings.WalkingBob);
  end;
  if Clock >= Schedule.Arrive then Exit;
  // 移動中は階数表示を見上げ、到着の直前に視線を正面へ戻す。
  AimWeight := 1-Progress(Clock,Max(Schedule.StartTurn,Schedule.Arrive-0.45),Schedule.Arrive);
  Gaze := EvaluateGaze(Clock,Settings.GazePeriod,Settings.GazeX,Settings.GazeY);
  Result.Yaw := Result.Yaw+DegToRad(Gaze.Yaw*AimWeight);
  Result.Pitch := DegToRad((12*TurnProgress+Gaze.Pitch)*AimWeight);
end;

end.
