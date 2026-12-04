unit ElevatorFX_Audio;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// SYNC_Elevator の駆動音と到着音を、映像と共通の時刻から合成する。

interface

uses AviUtl2FilterTypes, ElevatorFX_Settings;

// ホストから要求された区間に float32 PCM をチャンネル別に設定する。
function RenderElevatorAudio(Audio: PFILTER_PROC_AUDIO; const S: TFxSettings): Boolean;

implementation

uses System.Math, ElevatorFX_Timeline;

function Tone(Frequency, Age: Double): Double; inline;
begin
  Result := Sin(2*Pi*Frequency*Age);
end;

function Pulse(Age, Duration: Double): Double; inline;
begin
  Result := 0;
  if (Age >= 0) and (Age < Duration) then
    Result := Ease(Age/0.007)*Sqr(1-Age/Duration);
end;

function Motor(Age, Duration, Pitch: Double): Double;
var
  Gain: Double;
begin
  Result := 0;
  if (Age < 0) or (Age >= Duration) then Exit;
  Gain := Ease(Min(Age,Duration-Age)/Min(0.24,Duration/2));
  Result := Gain*(0.59*Tone(Pitch,Age)+0.24*Tone(Pitch*2.02,Age)+0.17*Tone(Pitch*3.31,Age));
end;

function SampleAt(const Schedule: TSchedule; Seconds, Gain, MotorPitch, ChimePitch: Double): Single;
var
  Age,Value: Double;
begin
  Value := 0.18*Motor(Seconds-Schedule.StartOpen,Schedule.StartBoard-Schedule.StartOpen,MotorPitch*1.79);
  Value := Value+0.2*Motor(Seconds-Schedule.StartClose,Schedule.EndClose-Schedule.StartClose,MotorPitch*1.42);
  Age := Seconds-Schedule.EndClose;
  if (Schedule.EndClose > Schedule.StartClose) and (Age >= 0) and (Age < 0.11) then
    Value := Value+Pulse(Age,0.11)*(Tone(122,Age)+0.56*Tone(467,Age))*0.23;
  Value := Value+0.21*Motor(Seconds-Schedule.StartTravel,Schedule.Arrive-Schedule.StartTravel,MotorPitch);
  Age := Seconds-Schedule.Arrive;
  if (Schedule.Direction <> 0) and (Age >= 0) and (Age < 1.15) then
  begin
    Value := Value+Pulse(Age,0.76)*(Tone(ChimePitch,Age)+0.25*Tone(2.81*ChimePitch,Age))*0.37;
    Age := Age-0.17;
    if Age >= 0 then
      Value := Value+Pulse(Age,0.96)*(Tone(1.5*ChimePitch,Age)+0.22*Tone(3.73*ChimePitch,Age))*0.28;
  end;
  Value := Value+0.18*Motor(Seconds-Schedule.ArrivalOpen,Schedule.StartExit-Schedule.ArrivalOpen,MotorPitch*1.79);
  Result := EnsureRange(Value*Gain,-1.0,1.0);
end;

function RenderElevatorAudio(Audio: PFILTER_PROC_AUDIO; const S: TFxSettings): Boolean;
var
  Obj: POBJECT_INFO;
  Schedule: TSchedule;
  Samples: TArray<Single>;
  I, Channel, SampleRate: Integer;
  Gain,MotorPitch,ChimePitch: Double;
begin
  Result := False;
  Obj := Audio^.Object_;
  if (Obj^.SampleNum <= 0) or (Obj^.SampleNum > 1000000) or
    (Obj^.ChannelNum <= 0) or (Obj^.ChannelNum > 32) then Exit;
  SetLength(Samples,Obj^.SampleNum);
  if (S.SoundVolume > 0) and (Audio^.Scene <> nil) and (Audio^.Scene^.SampleRate > 0) then
  begin
    SampleRate := Audio^.Scene^.SampleRate;
    Schedule := MakeSchedule(S);
    Gain := S.SoundVolume/100;
    MotorPitch := 66;
    if S.Appearance.Kind in [ekFreight,ekConstruction,ekMine] then MotorPitch := MotorPitch*0.79;
    ChimePitch := 698.46;
    if S.Appearance.Era <= eeEarlyShowa then ChimePitch := 523.25;
    for I := 0 to High(Samples) do
      Samples[I] := SampleAt(Schedule,(Double(Obj^.SampleIndex)+I)/SampleRate,Gain,MotorPitch,ChimePitch);
  end;
  for Channel := 0 to Obj^.ChannelNum-1 do
    Audio^.SetSampleData(@Samples[0],Channel);
  Result := True;
end;

end.
