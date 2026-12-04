unit ElevatorFX_Displays;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// SYNC_Elevator のストローク・LED パターンを表示板の3D面に描く。

interface

uses ElevatorFX_Settings, ElevatorFX_Timeline, ElevatorFX_Mesh;

procedure FloorDisplay(var Mesh: TMeshBuilder; const A: TAppearance;
  const Schedule: TSchedule; const Pose: TFramePose; X,Y,Z: Single; TowardHall: Boolean; FaceScale: Single = 1);

implementation

uses System.Math, System.SysUtils, ElevatorFX_Geometry;

const
  Digits: array['0'..'9'] of string = (
    '30608193968869391806031130', '225059/2989', '0211306081938465370999',
    '013060819284644464859697793908', '79700696', '90100443749688693908',
    '8050210406183969889684633305', '009039', '44231221406081928364351607297998966444',
    '9466361503113060819396784919');
  Masks: array['0'..'9'] of Byte = ($3F,$06,$5B,$4F,$66,$6D,$7D,$07,$7F,$6F);
  Dots: array['0'..'9',0..6] of Byte = (
    (14,17,19,21,25,17,14), (4,12,4,4,4,4,14), (14,17,1,2,4,8,31),
    (30,1,1,14,1,1,30), (2,6,10,18,31,2,2), (31,16,16,30,1,1,30),
    (14,16,16,30,17,17,14), (31,1,2,4,8,8,8), (14,17,17,14,17,17,14),
    (14,17,17,15,1,1,14));
  Segments: array[0..6,0..3] of Single = (
    (0.18,0.06,0.82,0.06), (0.86,0.12,0.86,0.43), (0.86,0.57,0.86,0.88),
    (0.18,0.94,0.82,0.94), (0.14,0.57,0.14,0.88), (0.14,0.12,0.14,0.43),
    (0.18,0.50,0.82,0.50));

procedure FloorDisplay(var Mesh: TMeshBuilder; const A: TAppearance;
  const Schedule: TSchedule; const Pose: TFramePose; X,Y,Z: Single; TowardHall: Boolean; FaceScale: Single);
var
  SignX, FaceZ, TextZ, Angle, Fraction, DX, DY: Single;
  Color, Housing: Cardinal;
  I: Integer;
  LabelText: string;

  function WorldX(LocalX: Single): Single;
  begin
    Result := X+SignX*LocalX*FaceScale;
  end;

  procedure Rect(X0,X1,Y0,Y1,AtZ: Single; RGB: Cardinal);
  begin
    ZFace(Mesh,RGB, X+Min(SignX*X0,SignX*X1)*FaceScale,X+Max(SignX*X0,SignX*X1)*FaceScale,
      Y+Y0*FaceScale,Y+Y1*FaceScale,AtZ,TowardHall,1,True);
  end;

  procedure Line(X0,Y0,X1,Y1,Width: Single; RGB: Cardinal);
  begin
    Stroke(Mesh,RGB,WorldX(X0),Y+Y0*FaceScale,WorldX(X1),Y+Y1*FaceScale,TextZ,Width*FaceScale,TowardHall,True);
  end;

  procedure Text(const S: string; CenterX, CenterY, Height: Single; Style: TIndicatorStyle);
  var
    I, Col, Row, Previous: Integer;
    Ch: Char;
    Data: string;
    W, H, Left, Top, PX, PY: Single;
  begin
    H := Height;
    W := H*0.57;
    Left := CenterX-(Length(S)*1.18-0.18)*W*0.5;
    Top := CenterY-H*0.5;
    for Ch in S do
    begin
      if CharInSet(Ch,['0'..'9']) and (Style = isSegment) then
      begin
        for I := 0 to High(Segments) do
          if (Masks[Ch] and (1 shl I)) <> 0 then
            Line(Left+W*Segments[I,0],Top+H*Segments[I,1],
              Left+W*Segments[I,2],Top+H*Segments[I,3],W*0.13,Color);
      end
      else if CharInSet(Ch,['0'..'9']) and (Style = isDots) then
      begin
        for Row := 0 to 6 do
          for Col := 0 to 4 do
            if (Dots[Ch,Row] and (16 shr Col)) <> 0 then
            begin
              PX := Left+Col*W/5;
              PY := Top+Row*H/7;
              Rect(PX,PX+0.14*W,PY,PY+0.1*H,TextZ,Color);
            end;
      end
      else
      begin
        case Ch of
          '0'..'9': Data := Digits[Ch];
          'B': Data := '0900507182654606/46668788896909';
          'F': Data := '090090/0595';
          else Data := '';
        end;
        I := 1;
        Previous := 0;
        while I < Length(Data) do
        begin
          if Data[I] = '/' then
          begin
            Previous := 0;
            Inc(I);
            Continue;
          end;
          if Previous <> 0 then
            Line(Left+W*(Ord(Data[Previous])-Ord('0'))/9,
              Top+H*(Ord(Data[Previous+1])-Ord('0'))/9,
              Left+W*(Ord(Data[I])-Ord('0'))/9,
              Top+H*(Ord(Data[I+1])-Ord('0'))/9,W*0.095,Color);
          Previous := I;
          Inc(I,2);
        end;
      end;
      Left := Left+W*1.18;
    end;
  end;

begin
  SignX := -1;
  if TowardHall then SignX := 1;
  FaceZ := Z-SignX*2;
  TextZ := Z-SignX*3;
  Color := A.Colors[crAccent];
  Housing := $16252F;
  if A.Indicator = isNeedle then Housing := $433122;
  // 表示板の向きで横軸も反転させ、内側、外側の両方から文字を読めるようにする。
  Box(Mesh,Shade(A.Colors[crDoor],0.75),X-110*FaceScale,X+110*FaceScale,
    Y-39*FaceScale,Y+39*FaceScale,Z-1,Z+1);
  Rect(-104,104,-33,33,FaceZ,Housing);
  LabelText := FloorLabel(Pose.FloorIndex);
  case A.Indicator of
    isNeedle:
      begin
        for I := 0 to 8 do
        begin
          Angle := DegToRad(-160+I*17.5);
          DX := Cos(Angle);
          DY := Sin(Angle);
          Line(-52+DX*25,18+DY*25,-52+DX*30,18+DY*30,1.7,$D7C6A5);
        end;
        Fraction := EnsureRange((Pose.FloorPosition-Min(Schedule.FromIndex,Schedule.ToIndex))/
          Max(1,Abs(Schedule.ToIndex-Schedule.FromIndex)),0.0,1.0);
        Angle := DegToRad(-160+140*Fraction);
        Line(-52,18,-52+Cos(Angle)*25,18+Sin(Angle)*25,3.5,Color);
        Text(LabelText,30,0,31,isNeedle);
      end;
    isLamps:
      begin
        Color := Shade(A.Colors[crAccent],0.48);
        Text(FloorLabel(Max(-99,Pose.FloorIndex-1)),-68,1,21,isLamps);
        Text(FloorLabel(Min(98,Pose.FloorIndex+1)),68,1,21,isLamps);
        Color := A.Colors[crAccent];
        Rect(-38,38,-25,25,Z-SignX*2.5,$39444B);
        Text(LabelText,0,0,30,isLamps);
      end;
  else
    if A.Indicator = isFuture then
    begin
      Rect(-92,92,-29,-27,TextZ,Color);
      Rect(-92,92,27,29,TextZ,Color);
    end;
    Text(LabelText,-12,0,41,A.Indicator);
    if Pose.Direction <> 0 then
    begin
      Line(72,16*Pose.Direction,72,-16*Pose.Direction,3.5,Color);
      Line(61,-4*Pose.Direction,72,-16*Pose.Direction,3.5,Color);
      Line(83,-4*Pose.Direction,72,-16*Pose.Direction,3.5,Color);
    end;
  end;
end;

end.
