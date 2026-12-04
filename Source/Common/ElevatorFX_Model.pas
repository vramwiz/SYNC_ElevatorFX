unit ElevatorFX_Model;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// かご・乗り場・扉の立体形状を保持する。二つの描画方式で同じ頂点を使う。

interface

uses ElevatorFX_Settings, ElevatorFX_Timeline, ElevatorFX_Mesh;

type
  TScenePart = (spCabin, spCabinDepthDetails, spCabinFaceDetails, spEntrance, spFacade,
    spHall, spSpriteSurround, spVista, spVistaFloors, spShaft, spDoors, spHallDisplay,
    spHallSideDisplay, spCabDisplay);

  TElevatorModel = class
  private
    FParts: array[TScenePart] of TMeshBuilder;
    FAppearance: TAppearance;
    FHallVariant: THallVariant;
    FValid: Boolean;
    FOpen: Double;
    FFloor, FDirection, FFrom, FTo: Integer;
    FNeedlePosition: Double;
    procedure BuildCabin(const A: TAppearance);
    procedure BuildCabinTrim(const A: TAppearance; CabinSide: Single);
    procedure BuildEntrance(const A: TAppearance);
    procedure BuildShaft;
    procedure BuildVista;
    procedure BuildVistaFloors;
    procedure BuildDoors(const A: TAppearance; Opening: Single);
  public
    // かご・表示・乗り場を現在のフレームに揃え、変更のある部分だけ更新する。
    procedure Update(const A: TAppearance; const Schedule: TSchedule; const Pose: TFramePose;
      HallVariant: THallVariant);
    // 頂点はモデルが所有する。このメッシュの作り直しまで借用できる。
    function Part(Kind: TScenePart): TMeshBuilder;
  end;

function ShowPart(Kind: TScenePart; const Settings: TFxSettings; const Pose: TFramePose): Boolean;
function PartY(Kind: TScenePart; const Pose: TFramePose): Single;

implementation

uses System.Math, ElevatorFX_Geometry, ElevatorFX_Displays, ElevatorFX_Hall;

type
  TCabinWidths = record
    CabinHalf, DoorHalf: Integer;
  end;

const
  StandardCabinSide = 520;
  StandardDoorHalf = 306;
  CabinBack = -DoorZ;
  DoorTop = -461;
  HallSide = 1210;
  VistaFloorPitch = 1200;
  CabinWidths: array[TElevatorKind] of TCabinWidths = (
    (CabinHalf:StandardCabinSide; DoorHalf:StandardDoorHalf),
    (CabinHalf:StandardCabinSide; DoorHalf:StandardDoorHalf),
    (CabinHalf:StandardCabinSide; DoorHalf:StandardDoorHalf),
    (CabinHalf:StandardCabinSide; DoorHalf:StandardDoorHalf),
    (CabinHalf:StandardCabinSide; DoorHalf:StandardDoorHalf),
    (CabinHalf:420; DoorHalf:252),
    (CabinHalf:670; DoorHalf:430),
    (CabinHalf:560; DoorHalf:330));

function TElevatorModel.Part(Kind: TScenePart): TMeshBuilder;
begin
  Result := FParts[Kind];
end;

function ShowPart(Kind: TScenePart; const Settings: TFxSettings; const Pose: TFramePose): Boolean;
var
  Sprite: Boolean;
begin
  Sprite := Settings.Performance <> pfFirstPerson;
  case Kind of
    spCabinDepthDetails: Result := not Sprite;
    spCabinFaceDetails: Result := Sprite;
    spEntrance, spDoors, spCabDisplay: Result := not Pose.FrontCabinOnly;
    spFacade, spHall: Result := Settings.Hall and not Pose.FrontCabinOnly and
      (Sprite or (Pose.Direction = 0));
    spHallDisplay: Result := Settings.Hall and not Sprite and (Pose.Direction = 0);
    spHallSideDisplay: Result := Settings.Hall and Sprite and
      (Pose.Yaw = 0) and not Pose.FrontCabinOnly;
    spSpriteSurround: Result := Settings.Hall and Sprite;
    spShaft: Result := Settings.Hall and (Pose.Direction <> 0) and
      ((Settings.Performance = pfBackSprite) or
       (not Sprite and (Settings.Appearance.Door in [dsGlass,dsLattice])));
  else
    Result := True;
  end;
end;

function PartY(Kind: TScenePart; const Pose: TFramePose): Single;
begin
  case Kind of
    spCabin, spCabinDepthDetails, spCabinFaceDetails, spEntrance, spCabDisplay, spDoors:
      Result := Pose.CabinOffsetY;
    spShaft: Result := (Pose.FloorPosition-Floor(Pose.FloorPosition))*305;
    spVista: Result := Pose.FloorPosition*122;
    spVistaFloors: Result := (Pose.FloorPosition-Floor(Pose.FloorPosition))*VistaFloorPitch;
  else
    Result := 0;
  end;
end;

procedure TElevatorModel.BuildCabin(const A: TAppearance);
var
  Wall, Trim, FloorColor, Rail, Light, CeilingColor: Cardinal;
  Glass, Cage: Boolean;
  X, Z: Integer;
  Side: Integer;
  Edge, Inner, PanelX, PanelZ, ScaleX, LightX, CabinSide: Single;
  I, J: Integer;
begin
  FParts[spCabin].Clear;
  FParts[spCabinDepthDetails].Clear;
  FParts[spCabinFaceDetails].Clear;
  Wall := A.Colors[crWall];
  Trim := A.Colors[crDoor];
  FloorColor := A.Colors[crFloor];
  CabinSide := CabinWidths[A.Kind].CabinHalf;
  ScaleX := CabinSide/StandardCabinSide;
  Light := $FFF3D9;
  if A.Era >= eeHeisei then Light := $F7FAFC;
  CeilingColor := Shade(Wall,0.72);
  if A.Era = eeReiwa then CeilingColor := Shade(Wall,1.20);
  Glass := A.Kind = ekGlass;
  Cage := A.Kind in [ekConstruction,ekMine];
  YFace(FParts[spCabin],FloorColor,-CabinSide,CabinSide,CabinFloor,DoorZ,CabinBack);
  YFace(FParts[spCabin],CeilingColor,-CabinSide,CabinSide,CabinCeiling,DoorZ,CabinBack,True);
  for X := -2 to 2 do
    YFace(FParts[spCabin],Shade(FloorColor,1.14),X*190*ScaleX-1,X*190*ScaleX+1,
      CabinFloor-0.5,DoorZ,CabinBack);
  for Z := -2 to 2 do
    YFace(FParts[spCabin],Shade(FloorColor,1.14),-CabinSide,CabinSide,
      CabinFloor-0.5,Z*182-1,Z*182+1);
  for I := -1 to 1 do
  begin
    LightX := I*300*ScaleX;
    Box(FParts[spCabin],Shade(Trim,0.68),LightX-95,LightX+95,
      CabinCeiling,CabinCeiling+21,-300,300);
    YFace(FParts[spCabin],Light,LightX-84,LightX+84,CabinCeiling+22,-286,286,True,True);
  end;

  if Glass or Cage then
  begin
    ZFace(FParts[spCabin],Wall,-CabinSide,CabinSide,CabinCeiling,-430,CabinBack,True);
    ZFace(FParts[spCabin],Wall,-CabinSide,CabinSide,220,CabinFloor,CabinBack,True);
    if Glass then
      ZFace(FParts[spCabin],$83BBDA,-CabinSide,CabinSide,-430,220,CabinBack,True,0.18);
    for I := -3 to 3 do
    begin
      Box(FParts[spCabinDepthDetails],Trim,I*146-7,I*146+7,-430,220,CabinBack-14,CabinBack);
      ZFace(FParts[spCabinFaceDetails],Trim,I*146-7,I*146+7,-430,220,CabinBack-1,True);
    end;
  end
  else
  begin
    for I := -2 to 2 do
      ZFace(FParts[spCabin],Shade(Wall,0.98+0.035*(2-Abs(I))),
        (I*208-103)*ScaleX,(I*208+103)*ScaleX,CabinCeiling,CabinFloor,CabinBack,True);
    ZFace(FParts[spCabin],Shade(Wall,0.66),-CabinSide,CabinSide,
      CabinCeiling,CabinFloor,CabinBack+1,True);
  end;
  Rail := Shade(Trim,1.15);
  Box(FParts[spCabinDepthDetails],Rail,-CabinSide+47,CabinSide-47,65,86,CabinBack-32,CabinBack-14);
  // カットアウェイの内壁と同じ面の向きに揃え、裏側から手すりや桟だけが見えるのを防ぐ。
  ZFace(FParts[spCabinFaceDetails],Rail,-CabinSide+47,CabinSide-47,65,82,CabinBack-2,True);
  ZFace(FParts[spCabinFaceDetails],Shade(Rail,0.73),-CabinSide+47,CabinSide-47,82,86,CabinBack-2,True);
  for Side := -1 to 1 do
  begin
    if Side = 0 then Continue;
    Edge := Side*CabinSide;

    Inner := Edge-Side;
    if Glass and (Side > 0) then
    begin
      XFace(FParts[spCabin],Wall,Edge,CabinCeiling,-430,DoorZ,CabinBack,False);
      XFace(FParts[spCabin],Wall,Edge,220,CabinFloor,DoorZ,CabinBack,False);
      XFace(FParts[spCabin],$83BBDA,Edge,-430,220,DoorZ,CabinBack,False,0.18);
      for Z := -2 to 2 do
      begin
        Box(FParts[spCabinDepthDetails],Trim,Edge-14,Edge,-430,220,Z*186-7,Z*186+7);
        XFace(FParts[spCabinFaceDetails],Trim,Inner,-430,220,Z*186-7,Z*186+7,False);
      end;
    end
    else
    begin
      XFace(FParts[spCabin],Shade(Wall,0.82),Edge,CabinCeiling,CabinFloor,DoorZ,CabinBack,Side < 0);
      for Z := -2 to 2 do
        XFace(FParts[spCabin],Shade(Wall,1.05-0.055*Abs(Z)),Inner,CabinCeiling+22,
          CabinFloor-80,Z*186-91,Z*186+91,Side < 0);
    end;
    Box(FParts[spCabinDepthDetails],Rail,Edge-Min(0,Side)*26-Max(0,Side)*43,
      Edge+Max(0,-Side)*43-Max(0,Side)*26,65,86,-352,367);
    XFace(FParts[spCabinFaceDetails],Rail,Inner-Side,65,82,-352,367,Side < 0);
    XFace(FParts[spCabinFaceDetails],Shade(Rail,0.73),Inner-Side,82,86,-352,367,Side < 0);
    XFace(FParts[spCabin],Shade(Trim,0.7),Inner,CabinFloor-57,CabinFloor,DoorZ,CabinBack,Side < 0);
    if A.Era = eeFuture then
      XFace(FParts[spCabin],A.Colors[crAccent],Inner-Side,CabinCeiling+56,
        CabinCeiling+63,DoorZ,CabinBack,Side < 0);
  end;

  BuildCabinTrim(A,CabinSide);
  PanelX := CabinWidths[A.Kind].DoorHalf+104;
  PanelZ := DoorZ+27;
  Box(FParts[spCabin],Shade(Trim,0.73),PanelX-46,PanelX+46,-346,160,PanelZ-12,PanelZ+10);
  if A.Panel = psTouch then
    ZFace(FParts[spCabin],$1B2A32,PanelX-41,PanelX+41,-340,154,PanelZ+11,False);
  for J := 0 to 5 do
    for I := -1 to 1 do
    begin
      X := Round(PanelX+I*23);
      if A.Panel = psTouch then
        ZFace(FParts[spCabin],Shade(A.Colors[crAccent],0.61),X-6,X+6,
          -268+J*48,-256+J*48,PanelZ+12,False,1,True)
      else
        Box(FParts[spCabin],Trim,X-8,X+8,-270+J*48,-254+J*48,PanelZ+10,PanelZ+17);
    end;
end;

procedure TElevatorModel.BuildCabinTrim(const A: TAppearance; CabinSide: Single);
var
  Metal, Wall: Cardinal;
  Left, Right: Single;
  Panel: Integer;

  procedure Band(Top, Bottom: Single; Color: Cardinal);
  begin
    ZFace(FParts[spCabin],Color,-CabinSide+2,CabinSide-2,Top,Bottom,CabinBack-2,True);
    XFace(FParts[spCabin],Color,-CabinSide+2,Top,Bottom,DoorZ+14,CabinBack-2,True);
    XFace(FParts[spCabin],Color,CabinSide-2,Top,Bottom,DoorZ+14,CabinBack-2,False);
  end;

begin
  Metal := A.Colors[crDoor];
  Wall := A.Colors[crWall];
  case A.Kind of
    ekHome:
      begin
        Band(177,357,Shade(Wall,0.77));
        Band(158,177,Shade(Metal,0.86));
      end;
    ekHospital:
      begin
        Band(179,224,Shade(Metal,0.64));
        Band(224,232,Shade(Metal,0.51));
      end;
    ekHotel:
      begin
        Band(240,253,Shade(Metal,1.12));
        for Panel := -1 to 1 do
        begin
          Left := Panel*278-123;
          Right := Panel*278+123;
          ZFace(FParts[spCabin],Metal,Left,Right,-466,-5,CabinBack-2,True);
          ZFace(FParts[spCabin],Shade(Wall,1.25),Left+6,Right-6,-460,-11,CabinBack-3,True);
        end;
      end;
  end;
end;

procedure TElevatorModel.BuildEntrance(const A: TAppearance);
var
  Edge: Cardinal;
  CabinSide, DoorHalf: Integer;
begin
  FParts[spEntrance].Clear;
  CabinSide := CabinWidths[A.Kind].CabinHalf;
  DoorHalf := CabinWidths[A.Kind].DoorHalf;
  Edge := Shade(A.Colors[crDoor],0.83);
  Box(FParts[spEntrance],Edge,-DoorHalf-52,-DoorHalf,CabinCeiling,CabinFloor,DoorZ-38,DoorZ+14);
  Box(FParts[spEntrance],Edge,DoorHalf,DoorHalf+52,CabinCeiling,CabinFloor,DoorZ-38,DoorZ+14);
  Box(FParts[spEntrance],Edge,-DoorHalf,DoorHalf,CabinCeiling,DoorTop,DoorZ-38,DoorZ+14);
  Box(FParts[spEntrance],$777F83,-DoorHalf,DoorHalf,CabinFloor-4,CabinFloor+2,DoorZ-59,DoorZ+39);
  Box(FParts[spEntrance],Shade(A.Colors[crWall],1.08),-CabinSide,-DoorHalf-52,
    CabinCeiling,CabinFloor,DoorZ+2,DoorZ+14);
  Box(FParts[spEntrance],Shade(A.Colors[crWall],1.08),DoorHalf+52,CabinSide,
    CabinCeiling,CabinFloor,DoorZ+2,DoorZ+14);
end;

procedure TElevatorModel.BuildShaft;
var
  I: Integer;
begin
  FParts[spShaft].Clear;
  ZFace(FParts[spShaft],$242C2F,-HallSide,HallSide,-3400,3400,DoorZ-260,False);
  for I := -8 to 8 do
  begin
    Box(FParts[spShaft],$4A5455,-HallSide,HallSide,I*305,I*305+19,DoorZ-248,DoorZ-212);
    Box(FParts[spShaft],$667274,-220,-204,I*305,I*305+275,DoorZ-228,DoorZ-215);
    Box(FParts[spShaft],$667274,204,220,I*305,I*305+275,DoorZ-228,DoorZ-215);
  end;
end;

procedure TElevatorModel.BuildVista;
var
  I, X, Height, Z: Integer;
  Color: Cardinal;
begin
  FParts[spVista].Clear;
  ZFace(FParts[spVista],$ADCADA,-18000,18000,-76000,76000,11600,True,1,True);
  XFace(FParts[spVista],$ADCADA,9900,-76000,76000,-7600,11600,False);
  for I := -13 to 13 do
  begin
    X := I*595;
    Height := 820+((I+13)*337 mod 1885);
    Z := 5300+((I+13)*689 mod 2400);
    Color := Shade($778B96,0.86+((I+13) mod 4)*0.08);
    Box(FParts[spVista],Color,X-257,X+257,3000-Height,3000,Z,Z+560);
    ZFace(FParts[spVista],Shade(Color,1.25),X-214,X+214,3120-Height,3200-Height,Z-1,True);
  end;
  YFace(FParts[spVista],$788C83,-13000,13000,3000,-7600,11600);
end;

procedure TElevatorModel.BuildVistaFloors;
const
  AtriumSide = 1470;
  AtriumBack = 1660;
  BeamColor = $879CA6;
var
  FloorNumber, Y: Integer;
begin
  // 繰り返す各階の梁で、遠景との速度差から昇降が見えるようにする。
  for FloorNumber := -6 to 5 do
  begin
    Y := CabinFloor+FloorNumber*VistaFloorPitch;
    Box(FParts[spVistaFloors],BeamColor,-2680,AtriumSide+80,
      Y-83,Y,AtriumBack,AtriumBack+160);
    Box(FParts[spVistaFloors],Shade(BeamColor,1.22),-2680,AtriumSide+80,
      Y-99,Y-83,AtriumBack-12,AtriumBack+160);
    Box(FParts[spVistaFloors],BeamColor,AtriumSide,AtriumSide+160,
      Y-83,Y,DoorZ+100,AtriumBack);
    Box(FParts[spVistaFloors],Shade(BeamColor,1.22),AtriumSide-12,AtriumSide+160,
      Y-99,Y-83,DoorZ+100,AtriumBack);
  end;
end;

procedure TElevatorModel.BuildDoors(const A: TAppearance; Opening: Single);
const
  Z0 = DoorZ-17;
  Z1 = DoorZ+1;
  MidY = (DoorTop+CabinFloor)*0.5;
var
  Metal, Trim: Cardinal;
  I, DoorHalf: Integer;
  Half, X0, X1, Shift: Single;

  procedure Leaf(Left,Right,Top,Bottom,FromZ: Single; IsGlass: Boolean);
  begin
    Left := Max(-DoorHalf,Left);
    Right := Min(DoorHalf,Right);
    Top := Max(DoorTop,Top);
    Bottom := Min(CabinFloor-4,Bottom);
    if (Right-Left < 0.1) or (Bottom-Top < 0.1) then Exit;
    if IsGlass and (Right-Left > 36) and (Bottom-Top > 36) then
    begin
      Box(FParts[spDoors],Trim,Left,Left+17,Top,Bottom,FromZ,FromZ+18);
      Box(FParts[spDoors],Trim,Right-17,Right,Top,Bottom,FromZ,FromZ+18);
      Box(FParts[spDoors],Trim,Left+17,Right-17,Top,Top+18,FromZ,FromZ+18);
      Box(FParts[spDoors],Trim,Left+17,Right-17,Bottom-28,Bottom,FromZ,FromZ+18);
      ZFace(FParts[spDoors],$8FC8DA,Left+17,Right-17,Top+18,Bottom-28,FromZ+9,True,0.33);
      ZFace(FParts[spDoors],$8FC8DA,Left+17,Right-17,Top+18,Bottom-28,FromZ+9,False,0.33);
    end
    else
    begin
      Box(FParts[spDoors],Metal,Left,Right,Top,Bottom,FromZ,FromZ+18);
      if (Right-Left > 20) and (Bottom-Top > 21) then
      begin
        ZFace(FParts[spDoors],Shade(Metal,1.04),Left+8,Left+(Right-Left)*0.54,
          Top+20,Bottom-1,FromZ-0.5,True);
        ZFace(FParts[spDoors],Shade(Metal,1.04),Left+8,Left+(Right-Left)*0.54,
          Top+20,Bottom-1,FromZ+18.5,False);
        ZFace(FParts[spDoors],Shade(Metal,0.90),Right-4,Right,Top+20,Bottom-1,FromZ-0.5,True);
        ZFace(FParts[spDoors],Shade(Metal,0.90),Left,Left+4,Top+20,Bottom-1,FromZ+18.5,False);
      end;
      if Top+18 < Bottom then
      begin
        ZFace(FParts[spDoors],Trim,Left,Right,Top+14,Top+18,FromZ-1,True);
        ZFace(FParts[spDoors],Trim,Left,Right,Top+14,Top+18,FromZ+19,False);
      end;
    end;
  end;

  procedure Lattice(Left, Right: Single);
  var
    J: Integer;
    A0,A1,Band: Single;
  begin
    Band := Min(10.0,(Right-Left)/8);
    for J := 0 to 5 do
    begin
      A0 := Left+(Right-Left)*J/6;
      A1 := Left+(Right-Left)*(J+1)/6;
      Box(FParts[spDoors],Metal,A0,A0+Band,DoorTop,CabinFloor-5,Z0,Z1);
      Stroke(FParts[spDoors],Trim,A0,DoorTop+23,A1,CabinFloor-24,Z0-0.3,Band,True);
      Stroke(FParts[spDoors],Trim,A0,CabinFloor-24,A1,DoorTop+23,Z0-0.5,Band,True);
      Stroke(FParts[spDoors],Trim,A0,DoorTop+23,A1,CabinFloor-24,Z1+0.3,Band,False);
      Stroke(FParts[spDoors],Trim,A0,CabinFloor-24,A1,DoorTop+23,Z1+0.5,Band,False);
    end;
    for J := 0 to 3 do
      Box(FParts[spDoors],Metal,Left,Right,DoorTop+J*275,DoorTop+8+J*275,Z0,Z1);
  end;

begin
  FParts[spDoors].Clear;
  if Opening >= 1 then Exit;
  DoorHalf := CabinWidths[A.Kind].DoorHalf;
  Metal := A.Colors[crDoor];
  Trim := Shade(Metal,0.78);
  Half := DoorHalf*Opening;
  case A.Door of
    dsSingle: Leaf(-DoorHalf+2*Half,DoorHalf,DoorTop,CabinFloor,Z0,False);
    dsLattice:
      begin
        Lattice(-DoorHalf,-Half);
        Lattice(Half,DoorHalf);
      end;
    dsMulti:
      for I := 0 to 1 do
      begin
        X0 := 0.5*DoorHalf*I;
        X1 := 0.5*DoorHalf*(I+1);
        Shift := Half/(1+I);
        Leaf(X0+Shift,X1+Shift,DoorTop,CabinFloor,Z0-20*I,False);
        Leaf(-X1-Shift,-X0-Shift,DoorTop,CabinFloor,Z0-20*I,False);
      end;
    dsFreight:
      begin
        Shift := (CabinFloor-DoorTop)*Opening*0.5;
        Leaf(-DoorHalf,DoorHalf,DoorTop,MidY-2-Shift,Z0,False);
        Leaf(-DoorHalf,DoorHalf,MidY+2+Shift,CabinFloor,Z0,False);
      end;
  else
    Leaf(-DoorHalf,-Half-0.8,DoorTop,CabinFloor,Z0,A.Door = dsGlass);
    Leaf(Half+0.8,DoorHalf,DoorTop,CabinFloor,Z0,A.Door = dsGlass);
  end;
end;

procedure TElevatorModel.Update(const A: TAppearance; const Schedule: TSchedule; const Pose: TFramePose;
  HallVariant: THallVariant);
var
  AppearanceChanged: Boolean;
begin
  AppearanceChanged := not FValid or not A.SameAs(FAppearance);
  if AppearanceChanged then
  begin
    FValid := False;
    BuildCabin(A);
    BuildEntrance(A);
    BuildShaft;
    FParts[spVista].Clear;
    FParts[spVistaFloors].Clear;
    if A.Kind in [ekGlass,ekConstruction,ekMine] then BuildVista;
    if A.Kind = ekGlass then BuildVistaFloors;
  end;
  if AppearanceChanged or (FHallVariant <> HallVariant) then
  begin
    FValid := False;
    BuildLanding(FParts[spFacade],FParts[spHall],FParts[spSpriteSurround],A,HallVariant,
      CabinWidths[A.Kind].DoorHalf);
  end;
  if AppearanceChanged or (FOpen <> Pose.DoorOpen) then
    BuildDoors(A, Pose.DoorOpen);
  if AppearanceChanged or (FFloor <> Pose.FloorIndex) or (FDirection <> Pose.Direction) or
     (FFrom <> Schedule.FromIndex) or (FTo <> Schedule.ToIndex) or
     ((A.Indicator = isNeedle) and (FNeedlePosition <> Pose.FloorPosition)) then
  begin
    FParts[spHallDisplay].Clear;
    FParts[spHallSideDisplay].Clear;
    FParts[spCabDisplay].Clear;
    FloorDisplay(FParts[spHallDisplay],A,Schedule,Pose,0,-537,DoorZ-46,True);
    FloorDisplay(FParts[spHallSideDisplay],A,Schedule,Pose,
      CabinWidths[A.Kind].DoorHalf+102,-160,DoorZ-46,True,0.58);
    FloorDisplay(FParts[spCabDisplay],A,Schedule,Pose,0,-535,DoorZ+24,False);
  end;
  FAppearance := A;
  FHallVariant := HallVariant;
  FOpen := Pose.DoorOpen;
  FFloor := Pose.FloorIndex;
  FDirection := Pose.Direction;
  FFrom := Schedule.FromIndex;
  FTo := Schedule.ToIndex;
  FNeedlePosition := Pose.FloorPosition;
  FValid := True;
end;

end.
