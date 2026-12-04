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
    FValid: Boolean;
    FOpen: Double;
    FFloor, FDirection, FFrom, FTo: Integer;
    FNeedlePosition: Double;
    procedure BuildCabin(const A: TAppearance);
    procedure BuildCabinTrim(const A: TAppearance; CabinSide: Single);
    procedure BuildEntrance(const A: TAppearance);
    procedure BuildHall(const A: TAppearance);
    procedure BuildSpriteSurround(const A: TAppearance; Tiles, Wall, Trim: Cardinal);
    procedure BuildVista;
    procedure BuildVistaFloors;
    procedure BuildDoors(const A: TAppearance; Opening: Single);
  public
    procedure Update(const A: TAppearance; const Schedule: TSchedule; const Pose: TFramePose);
    // 頂点はモデルが所有する。このメッシュの作り直しまで借用できる。
    function Part(Kind: TScenePart): TMeshBuilder;
  end;

function ShowPart(Kind: TScenePart; const Settings: TFxSettings; const Pose: TFramePose): Boolean;
function PartY(Kind: TScenePart; const Pose: TFramePose): Single;

implementation

uses System.Math, ElevatorFX_Geometry, ElevatorFX_Displays;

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
  HallCeiling = -770;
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
  Edge, Facade: Cardinal;
  CabinSide, DoorHalf: Integer;
begin
  FParts[spEntrance].Clear;
  FParts[spFacade].Clear;
  CabinSide := CabinWidths[A.Kind].CabinHalf;
  DoorHalf := CabinWidths[A.Kind].DoorHalf;
  Edge := Shade(A.Colors[crDoor],0.83);
  Facade := Shade(A.Colors[crWall],1.35);
  if A.Era = eeReiwa then Facade := Shade(A.Colors[crWall],0.96);
  Box(FParts[spEntrance],Edge,-DoorHalf-52,-DoorHalf,CabinCeiling,CabinFloor,DoorZ-38,DoorZ+14);
  Box(FParts[spEntrance],Edge,DoorHalf,DoorHalf+52,CabinCeiling,CabinFloor,DoorZ-38,DoorZ+14);
  Box(FParts[spEntrance],Edge,-DoorHalf,DoorHalf,CabinCeiling,DoorTop,DoorZ-38,DoorZ+14);
  Box(FParts[spEntrance],$777F83,-DoorHalf,DoorHalf,CabinFloor-4,CabinFloor+2,DoorZ-59,DoorZ+39);
  Box(FParts[spEntrance],Shade(A.Colors[crWall],1.08),-CabinSide,-DoorHalf-52,
    CabinCeiling,CabinFloor,DoorZ+2,DoorZ+14);
  Box(FParts[spEntrance],Shade(A.Colors[crWall],1.08),DoorHalf+52,CabinSide,
    CabinCeiling,CabinFloor,DoorZ+2,DoorZ+14);
  ZFace(FParts[spFacade],Facade,-HallSide,-DoorHalf-52,HallCeiling,CabinFloor,DoorZ-38,True);
  ZFace(FParts[spFacade],Facade,DoorHalf+52,HallSide,HallCeiling,CabinFloor,DoorZ-38,True);
  ZFace(FParts[spFacade],Facade,-DoorHalf-52,DoorHalf+52,HallCeiling,CabinCeiling,DoorZ-38,True);
  ZFace(FParts[spFacade],Shade(Facade,0.81),-HallSide,-DoorHalf-52,344,CabinFloor,DoorZ-39,True);
  ZFace(FParts[spFacade],Shade(Facade,0.81),DoorHalf+52,HallSide,344,CabinFloor,DoorZ-39,True);
end;

procedure TElevatorModel.BuildHall(const A: TAppearance);
const
  Width = HallSide;
  EndZ = -5450;
  Ceiling = HallCeiling;
var
  Tiles, Wall, Trim: Cardinal;
  I, J, Side, X, Z: Integer;
begin
  FParts[spHall].Clear;
  FParts[spShaft].Clear;
  Tiles := $777E7D;
  Wall := $B5C1BC;
  Trim := $586F73;
  if A.Era <= eeEarlyShowa then
  begin
    Tiles := $8F7C66;
    Wall := $BAA98D;
    Trim := $725646;
  end;
  if A.Kind in [ekFreight,ekConstruction,ekMine] then
  begin
    Tiles := $676B6C;
    Wall := $939892;
    Trim := $656A63;
  end;
  case A.Kind of
    ekHome:
      begin
        Tiles := $A4927B;
        Wall := $D7CEC0;
        Trim := $88725D;
      end;
    ekHospital:
      begin
        Tiles := $9DB6B3;
        Wall := $D6E6E1;
        Trim := $678E90;
      end;
    ekHotel:
      begin
        Tiles := $77635A;
        Wall := $A58E7D;
        Trim := $81674F;
      end;
  end;
  BuildSpriteSurround(A,Tiles,Wall,Trim);
  YFace(FParts[spHall],Tiles,-Width,Width,CabinFloor,EndZ,DoorZ);
  YFace(FParts[spHall],Shade(Wall,0.80),-Width,Width,Ceiling,EndZ,DoorZ,True);
  for I := -5 to 5 do
    YFace(FParts[spHall],Shade(Tiles,0.80),I*225-1,I*225+1,CabinFloor-1,EndZ,DoorZ);
  for J := 1 to 22 do
  begin
    Z := DoorZ-J*225;
    YFace(FParts[spHall],Shade(Tiles,0.80),-Width,Width,CabinFloor-1,Z-1,Z+1);
  end;
  for Side := -1 to 1 do
  begin
    if Side = 0 then Continue;
    X := Side*Width;
    XFace(FParts[spHall],Wall,X,Ceiling,CabinFloor,EndZ,DoorZ,Side < 0);
    XFace(FParts[spHall],Trim,X-Side,334,CabinFloor,EndZ,DoorZ,Side < 0);
    for J := 0 to 5 do
    begin
      // かご側を向いて降車するときにも、両側の区画が画角に入る。
      if J = 0 then Z := DoorZ-405
      else Z := DoorZ-J*835;
      XFace(FParts[spHall],Shade(Trim,0.92),X-Side,-495,341,Z-185,Z+185,Side < 0);
      XFace(FParts[spHall],Shade(Trim,1.21),X-2*Side,-455,327,Z-165,Z+165,Side < 0);
    end;
  end;
  for J := 0 to 7 do
  begin
    Z := -740-J*610;
    Box(FParts[spHall],Trim,-260,260,Ceiling,Ceiling+18,Z-111,Z+111);
    YFace(FParts[spHall],$F0F8F9,-249,249,Ceiling+19,Z-100,Z+100,True,True);
  end;
  ZFace(FParts[spHall],Shade(Wall,0.89),-Width,Width,Ceiling,CabinFloor,EndZ,False);
  Box(FParts[spHall],Trim,-490,490,-556,-477,EndZ+1,EndZ+15);
  ZFace(FParts[spHall],A.Colors[crAccent],-379,379,-524,-509,EndZ+16,False,1,True);
  Box(FParts[spHall],Shade(Trim,0.77),-381,381,-441,CabinFloor,EndZ+1,EndZ+6);
  ZFace(FParts[spHall],$7896A1,-329,-12,-395,322,EndZ+7,False);
  ZFace(FParts[spHall],$7896A1,12,329,-395,322,EndZ+7,False);

  ZFace(FParts[spShaft],$242C2F,-Width,Width,-3400,3400,DoorZ-260,False);
  for I := -8 to 8 do
  begin
    Box(FParts[spShaft],$4A5455,-Width,Width,I*305,I*305+19,DoorZ-248,DoorZ-212);
    Box(FParts[spShaft],$667274,-220,-204,I*305,I*305+275,DoorZ-228,DoorZ-215);
    Box(FParts[spShaft],$667274,204,220,I*305,I*305+275,DoorZ-228,DoorZ-215);
  end;
end;

procedure TElevatorModel.BuildSpriteSurround(const A: TAppearance; Tiles, Wall, Trim: Cardinal);
var
  Extent, FloorY, CeilingY, I, Joint: Integer;
begin
  FParts[spSpriteSurround].Clear;
  Extent := 6800;
  FloorY := CabinFloor+28;
  CeilingY := -783;
  if A.Kind in [ekGlass,ekConstruction,ekMine] then
  begin
    // 窓越しの建物と空を見せるため、外側の囲いは眺望メッシュより遠くに置く。
    Extent := 15000;
    FloorY := 3040;
    CeilingY := -5200;
  end;
  // かごと通路の周囲にも床、天井、壁を設け、乗降中の画角を覆う。
  YFace(FParts[spSpriteSurround],Tiles,-Extent,Extent,FloorY,-Extent,Extent);
  YFace(FParts[spSpriteSurround],Shade(Wall,0.83),-Extent,Extent,CeilingY,-Extent,Extent,True);
  XFace(FParts[spSpriteSurround],Shade(Wall,0.92),-Extent,-5400,4200,-Extent,Extent,True);
  XFace(FParts[spSpriteSurround],Shade(Wall,0.92),Extent,-5400,4200,-Extent,Extent,False);
  ZFace(FParts[spSpriteSurround],Wall,-Extent,Extent,-5400,4200,Extent,True);
  ZFace(FParts[spSpriteSurround],Wall,-Extent,Extent,-5400,4200,-Extent,False);
  for I := -12 to 12 do
  begin
    Joint := 480*I;
    YFace(FParts[spSpriteSurround],Shade(Tiles,0.92),Joint-2,Joint+2,FloorY-1,-Extent,Extent);
    YFace(FParts[spSpriteSurround],Shade(Tiles,0.92),-Extent,Extent,FloorY-1,Joint-2,Joint+2);
  end;
  ZFace(FParts[spSpriteSurround],Trim,-Extent,Extent,FloorY-112,FloorY,Extent-2,True);
  ZFace(FParts[spSpriteSurround],Trim,-Extent,Extent,FloorY-112,FloorY,-Extent+2,False);
  XFace(FParts[spSpriteSurround],Trim,-Extent+2,FloorY-112,FloorY,-Extent,Extent,True);
  XFace(FParts[spSpriteSurround],Trim,Extent-2,FloorY-112,FloorY,-Extent,Extent,False);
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

procedure TElevatorModel.Update(const A: TAppearance; const Schedule: TSchedule; const Pose: TFramePose);
var
  AppearanceChanged: Boolean;
begin
  AppearanceChanged := not FValid or not A.SameAs(FAppearance);
  if AppearanceChanged then
  begin
    FValid := False;
    BuildCabin(A);
    BuildEntrance(A);
    BuildHall(A);
    FParts[spVista].Clear;
    FParts[spVistaFloors].Clear;
    if A.Kind in [ekGlass,ekConstruction,ekMine] then BuildVista;
    if A.Kind = ekGlass then BuildVistaFloors;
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
  FOpen := Pose.DoorOpen;
  FFloor := Pose.FloorIndex;
  FDirection := Pose.Direction;
  FFrom := Schedule.FromIndex;
  FTo := Schedule.ToIndex;
  FNeedlePosition := Pose.FloorPosition;
  FValid := True;
end;

end.
