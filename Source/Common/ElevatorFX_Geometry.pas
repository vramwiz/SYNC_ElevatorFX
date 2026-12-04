unit ElevatorFX_Geometry;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 平面、箱、表示用ストロークを法線付き頂点へ変換する。

interface

uses ElevatorFX_Mesh;

// X/Y/Zの各範囲は小さい座標から大きい座標を指定する。
procedure XFace(var Mesh: TMeshBuilder; Color: Cardinal; X, Y0, Y1, Z0, Z1: Single;
  Positive: Boolean; Opacity: Single = 1);
procedure YFace(var Mesh: TMeshBuilder; Color: Cardinal; X0, X1, Y, Z0, Z1: Single;
  Downward: Boolean = False; Emissive: Boolean = False);
procedure ZFace(var Mesh: TMeshBuilder; Color: Cardinal; X0, X1, Y0, Y1, Z: Single;
  TowardHall: Boolean; Opacity: Single = 1; Emissive: Boolean = False);
procedure Box(var Mesh: TMeshBuilder; Color: Cardinal; X0, X1, Y0, Y1, Z0, Z1: Single);
procedure Stroke(var Mesh: TMeshBuilder; Color: Cardinal; X0,Y0,X1,Y1,Z,Width: Single;
  TowardHall: Boolean; Emissive: Boolean = False);
function Shade(Color: Cardinal; Factor: Single): Cardinal;

implementation

uses System.Math;

procedure XFace(var Mesh: TMeshBuilder; Color: Cardinal; X, Y0, Y1, Z0, Z1: Single;
  Positive: Boolean; Opacity: Single);
var
  A,B,C,D: TVec3;
begin
  A := Vec(X,Y0,Z0); B := Vec(X,Y1,Z0); C := Vec(X,Y1,Z1); D := Vec(X,Y0,Z1);
  if Positive then Mesh.Face(Color,A,B,C,D,Opacity)
  else Mesh.Face(Color,A,D,C,B,Opacity);
end;

procedure YFace(var Mesh: TMeshBuilder; Color: Cardinal; X0, X1, Y, Z0, Z1: Single;
  Downward, Emissive: Boolean);
var
  A,B,C,D: TVec3;
begin
  A := Vec(X0,Y,Z0); B := Vec(X1,Y,Z0); C := Vec(X1,Y,Z1); D := Vec(X0,Y,Z1);
  if Downward then Mesh.Face(Color,A,D,C,B,1,Emissive)
  else Mesh.Face(Color,A,B,C,D,1,Emissive);
end;

procedure ZFace(var Mesh: TMeshBuilder; Color: Cardinal; X0,X1,Y0,Y1,Z: Single;
  TowardHall: Boolean; Opacity: Single; Emissive: Boolean);
var
  A,B,C,D: TVec3;
begin
  A := Vec(X0,Y0,Z); B := Vec(X1,Y0,Z); C := Vec(X1,Y1,Z); D := Vec(X0,Y1,Z);
  if TowardHall then Mesh.Face(Color,A,D,C,B,Opacity,Emissive)
  else Mesh.Face(Color,A,B,C,D,Opacity,Emissive);
end;

procedure Box(var Mesh: TMeshBuilder; Color: Cardinal; X0,X1,Y0,Y1,Z0,Z1: Single);
begin
  if (X0 >= X1) or (Y0 >= Y1) or (Z0 >= Z1) then Exit;
  XFace(Mesh,Color,X0,Y0,Y1,Z0,Z1,False);
  XFace(Mesh,Color,X1,Y0,Y1,Z0,Z1,True);
  YFace(Mesh,Color,X0,X1,Y0,Z0,Z1);
  YFace(Mesh,Color,X0,X1,Y1,Z0,Z1,True);
  ZFace(Mesh,Color,X0,X1,Y0,Y1,Z0,True);
  ZFace(Mesh,Color,X0,X1,Y0,Y1,Z1,False);
end;

procedure Stroke(var Mesh: TMeshBuilder; Color: Cardinal; X0,Y0,X1,Y1,Z,Width: Single;
  TowardHall, Emissive: Boolean);
var
  DX,DY,Half: Single;
  A,B,C,D: TVec3;
begin
  DX := X1-X0;
  DY := Y1-Y0;
  if (DX = 0) and (DY = 0) then Exit;
  Half := 0.5*Width/Sqrt(Sqr(DX)+Sqr(DY));
  A := Vec(X0+DY*Half,Y0-DX*Half,Z);
  B := Vec(X1+DY*Half,Y1-DX*Half,Z);
  C := Vec(X1-DY*Half,Y1+DX*Half,Z);
  D := Vec(X0-DY*Half,Y0+DX*Half,Z);
  if TowardHall then Mesh.Face(Color,A,D,C,B,1,Emissive)
  else Mesh.Face(Color,A,B,C,D,1,Emissive);
end;

function Shade(Color: Cardinal; Factor: Single): Cardinal;
begin
  Result := Cardinal(Min(255, Round((Color and $FF)*Factor))) or
    (Cardinal(Min(255, Round(((Color shr 8) and $FF)*Factor))) shl 8) or
    (Cardinal(Min(255, Round((Color shr 16)*Factor))) shl 16);
end;

end.
