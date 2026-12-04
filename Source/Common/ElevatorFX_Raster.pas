unit ElevatorFX_Raster;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// SYNC_Escalator の透視投影、近平面クリップ、逆深度スパンを立体シーンに使う。

{$POINTERMATH ON}

interface

uses AviUtl2FilterTypes, ElevatorFX_Mesh, ElevatorFX_Timeline;

type
  TFaceVertices = array[0..2] of TVertexColorNorm;

  TPovRaster = class
  private
    FPixels: TArray<Cardinal>;
    FDepth: TArray<Single>;
    FWidth, FHeight: Integer;
    FEye, FRight, FDown, FForward: TVec3;
    FFocal, FCenterX, FCenterY: Double;
    procedure Rasterize(const A,B,C: TVec3; Color: Cardinal);
  public
    // 描画バッファは各インスタンスが所有する。寸法が無効なら False を返す。
    function BeginFrame(Width, Height: Integer; const Pose: TFramePose; Hall: Boolean; Focal: Double = 0): Boolean;
    function DepthOf(X,Y,Z: Single): Single;
    procedure Draw(const Vertices: TFaceVertices);
    // 呼び出し後のバッファは次の BeginFrame まで有効。
    function Finish: PPIXEL_RGBA;
  end;

implementation

uses System.Math;

const
  NearPlane = 8.5;
  MaxPixels = 16777216;

type
  TProjectedPoint = record
    X, Y, InvZ: Double;
  end;

function TPovRaster.BeginFrame(Width, Height: Integer; const Pose: TFramePose; Hall: Boolean; Focal: Double): Boolean;
var
  SY,CY,SP,CP: Double;
  I: Integer;
begin
  Result := (Width > 0) and (Height > 0) and (Width <= 8192) and (Height <= 8192) and
    (Int64(Width)*Height <= MaxPixels);
  if not Result then Exit;
  FWidth := Width;
  FHeight := Height;
  FCenterX := Width*0.5;
  FCenterY := Height*0.5;
  FFocal := Focal;
  if FFocal <= 0 then FFocal := Min(Height*0.77,Width*1.06);
  SinCos(Pose.Yaw,SY,CY);
  SinCos(Pose.Pitch,SP,CP);
  FRight := Vec(CY,0,-SY);
  FForward := Vec(SY*CP,-SP,CY*CP);
  FDown := Vec(SY*SP,CP,CY*SP);
  FEye := Vec(Pose.CameraX,Pose.CameraY,Pose.CameraZ);
  SetLength(FPixels,Width*Height);
  SetLength(FDepth,Width*Height);
  FillChar(FDepth[0],Length(FDepth)*SizeOf(Single),0);
  if Hall then
    for I := 0 to High(FPixels) do FPixels[I] := $FF303331
  else FillChar(FPixels[0],Length(FPixels)*SizeOf(Cardinal),0);
end;

function TPovRaster.DepthOf(X,Y,Z: Single): Single;
begin
  Result := Dot(Vec(X,Y,Z),FForward);
end;

function PixelBound(Position: Double; Limit: Integer): Integer; inline;
begin
  if Position <= 0.5 then Exit(0);
  if Position >= Limit+0.5 then Exit(Limit);
  Result := Trunc(Position-0.5);
  if Result+0.5 < Position then Inc(Result);
end;

function Over(Src, Dst: Cardinal): Cardinal; inline;
var
  Weight, RB, GA: Cardinal;
begin
  Weight := 256-(Src shr 24);
  RB := ((Dst and $00FF00FF)*Weight shr 8) and $00FF00FF;
  GA := (((Dst shr 8) and $00FF00FF)*Weight) and $FF00FF00;
  Result := Src+(RB or GA);
end;

procedure TPovRaster.Rasterize(const A,B,C: TVec3; Color: Cardinal);
var
  P0,P1,P2,Swap: TProjectedPoint;
  Area, DepthDX, DepthDY, LongSlope: Double;
  MidOnLeft, Solid: Boolean;

  function Project(const P: TVec3): TProjectedPoint;
  begin
    Result.InvZ := 1.0/P.Z;
    Result.X := FCenterX+FFocal*P.X*Result.InvZ;
    Result.Y := FCenterY+FFocal*P.Y*Result.InvZ;
  end;

  procedure DrawSpans(const First, Last: TProjectedPoint);
  var
    Y,X,L,R,Row,StartY,EndY: Integer;
    ShortSlope, LongX, ShortX: Double;
    Z,DZ: Single;
    Depth: PSingle;
    Pixels: PCardinal;
  begin
    if Last.Y-First.Y <= 1E-9 then Exit;
    StartY := PixelBound(First.Y,FHeight);
    EndY := PixelBound(Last.Y,FHeight);
    if StartY >= EndY then Exit;
    ShortSlope := (Last.X-First.X)/(Last.Y-First.Y);
    LongX := P0.X+(StartY+0.5-P0.Y)*LongSlope;
    ShortX := First.X+(StartY+0.5-First.Y)*ShortSlope;
    Row := StartY*FWidth;
    DZ := DepthDX;
    for Y := StartY to EndY-1 do
    begin
      if MidOnLeft then
      begin
        L := PixelBound(ShortX,FWidth);
        R := PixelBound(LongX,FWidth);
      end
      else
      begin
        L := PixelBound(LongX,FWidth);
        R := PixelBound(ShortX,FWidth);
      end;
      if L < R then
      begin
        Z := P0.InvZ+(L+0.5-P0.X)*DepthDX+(Y+0.5-P0.Y)*DepthDY;
        Depth := @FDepth[Row+L];
        Pixels := @FPixels[Row+L];
        if Solid then
          for X := L to R-1 do
          begin
            if Z > Depth^ then
            begin
              Depth^ := Z;
              Pixels^ := Color;
            end;
            Inc(Depth);
            Inc(Pixels);
            Z := Z+DZ;
          end
        else
          for X := L to R-1 do
          begin
            if Z > Depth^ then Pixels^ := Over(Color,Pixels^);
            Inc(Depth);
            Inc(Pixels);
            Z := Z+DZ;
          end;
      end;
      LongX := LongX+LongSlope;
      ShortX := ShortX+ShortSlope;
      Inc(Row,FWidth);
    end;
  end;

begin
  P0 := Project(A);
  P1 := Project(B);
  P2 := Project(C);
  if (Max(P0.X,Max(P1.X,P2.X)) < 0.5) or (Min(P0.X,Min(P1.X,P2.X)) > FWidth-0.5) then Exit;
  if P0.Y > P1.Y then begin Swap := P0; P0 := P1; P1 := Swap; end;
  if P1.Y > P2.Y then begin Swap := P1; P1 := P2; P2 := Swap; end;
  if P0.Y > P1.Y then begin Swap := P0; P0 := P1; P1 := Swap; end;
  if (P0.Y > FHeight-0.5) or (P2.Y < 0.5) or (P2.Y-P0.Y <= 1E-9) then Exit;
  Area := (P1.X-P0.X)*(P2.Y-P0.Y)-(P2.X-P0.X)*(P1.Y-P0.Y);
  if Abs(Area) < 1E-6 then Exit;
  DepthDX := ((P1.InvZ-P0.InvZ)*(P2.Y-P0.Y)-(P2.InvZ-P0.InvZ)*(P1.Y-P0.Y))/Area;
  DepthDY := ((P1.X-P0.X)*(P2.InvZ-P0.InvZ)-(P2.X-P0.X)*(P1.InvZ-P0.InvZ))/Area;
  LongSlope := (P2.X-P0.X)/(P2.Y-P0.Y);
  MidOnLeft := Area < 0;
  Solid := Color shr 24 = 255;
  DrawSpans(P0,P1);
  DrawSpans(P1,P2);
end;

procedure TPovRaster.Draw(const Vertices: TFaceVertices);
var
  Input: array[0..2] of TVec3;
  Clipped: array[0..3] of TVec3;
  V, Prev, Next: TVec3;
  Count,I: Integer;
  Color: Cardinal;
begin
  V := Subtract(Vec(Vertices[0].X,Vertices[0].Y,Vertices[0].Z),FEye);
  if Dot(V,Vec(Vertices[0].NX,Vertices[0].NY,Vertices[0].NZ)) >= 0 then Exit;
  for I := 0 to 2 do
  begin
    V := Subtract(Vec(Vertices[I].X,Vertices[I].Y,Vertices[I].Z),FEye);
    Input[I] := Vec(Dot(V,FRight),Dot(V,FDown),Dot(V,FForward));
  end;
  Count := 0;
  Prev := Input[2];
  for I := 0 to 2 do
  begin
    Next := Input[I];
    if (Prev.Z < NearPlane) <> (Next.Z < NearPlane) then
    begin
      Clipped[Count] := Add(Prev,Scale(Subtract(Next,Prev),(NearPlane-Prev.Z)/(Next.Z-Prev.Z)));
      Clipped[Count].Z := NearPlane;
      Inc(Count);
    end;
    if Next.Z >= NearPlane then
    begin
      Clipped[Count] := Next;
      Inc(Count);
    end;
    Prev := Next;
  end;
  if Count < 3 then Exit;
  with Vertices[0] do
    Color := Cardinal(Round(R*255)) or (Cardinal(Round(G*255)) shl 8) or
      (Cardinal(Round(B*255)) shl 16) or (Cardinal(Round(A*255)) shl 24);
  for I := 1 to Count-2 do Rasterize(Clipped[0],Clipped[I],Clipped[I+1],Color);
end;

function TPovRaster.Finish: PPIXEL_RGBA;
var
  I: Integer;
  Color, Alpha: Cardinal;
begin
  for I := 0 to High(FPixels) do
  begin
    Color := FPixels[I];
    Alpha := Color shr 24;
    if (Alpha > 0) and (Alpha < 255) then
      FPixels[I] := (Color and $FF000000) or
        (Min(255,(((Color shr 16) and $FF)*255+Alpha div 2) div Alpha) shl 16) or
        (Min(255,(((Color shr 8) and $FF)*255+Alpha div 2) div Alpha) shl 8) or
        Min(255,((Color and $FF)*255+Alpha div 2) div Alpha);
  end;
  Result := @FPixels[0];
end;

end.
