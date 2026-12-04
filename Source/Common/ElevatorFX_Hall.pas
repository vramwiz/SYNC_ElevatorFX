unit ElevatorFX_Hall;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 種類ごとの乗り場を、かごに接続するファサード・通路・立ち絵用背景として組み立てる。

interface

uses ElevatorFX_Settings, ElevatorFX_Mesh;

// 選択中の乗り場のメッシュを上書きする。DoorHalf は開口の半幅（モデル座標）。
procedure BuildLanding(var Facade, Hall, Surround: TMeshBuilder; const A: TAppearance;
  Variant: THallVariant; DoorHalf: Single);

implementation

uses System.Math, ElevatorFX_Geometry, ElevatorFX_Timeline;

type
  TFloorFinish = (ffTiles, ffLane, ffRunner);
  TWallDetail = (wdOffice, wdMall, wdShowcase, wdAtrium, wdPanorama, wdShutter, wdConcrete,
    wdScaffold, wdRock, wdRoom, wdClinic, wdWard);
  THallFinish = record
    Floor, Wall, Trim, Accent, Light: Cardinal;
    Ground: TFloorFinish;
    Detail: TWallDetail;
  end;

const
  HallSide = 1210;
  HallCeiling = -770;
  HallEnd = -5450;
  MallEnd = -6030;
  MallStoreFront = -740;
  MallAtriumEdge = 530;
  MallFarEdge = 2110;
  MallFarStore = 3080;
  MallLevelHeight = 1170;
  MallRoof = -2410;
  MallLowerFloor = CabinFloor+MallLevelHeight;
  MallUpperFloor = CabinFloor-MallLevelHeight;
  Finishes: array[TElevatorKind,THallVariant] of THallFinish = (
    ((Floor:$777E7D; Wall:$B5C1BC; Trim:$586F73; Accent:$8ADEFA; Light:$F0F8F9; Ground:ffTiles; Detail:wdOffice),
     (Floor:$B5AC9C; Wall:$F2E8D7; Trim:$ABB1AF; Accent:$647D81; Light:$FFF4DC; Ground:ffTiles; Detail:wdMall)),
    ((Floor:$889DAA; Wall:$CADBE0; Trim:$657F8B; Accent:$6DBBC8; Light:$F1FCFF; Ground:ffTiles; Detail:wdAtrium),
     (Floor:$626E84; Wall:$9DAFC6; Trim:$38495F; Accent:$64DAD6; Light:$CBF6FF; Ground:ffRunner; Detail:wdPanorama)),
    ((Floor:$666E70; Wall:$9B9D90; Trim:$495357; Accent:$D0A643; Light:$F1F4E8; Ground:ffLane; Detail:wdShutter),
     (Floor:$78746A; Wall:$ACA692; Trim:$465358; Accent:$DC8734; Light:$FFF0CE; Ground:ffLane; Detail:wdScaffold)),
    ((Floor:$6B6760; Wall:$959087; Trim:$64635F; Accent:$D29B3A; Light:$FFF4D6; Ground:ffLane; Detail:wdConcrete),
     (Floor:$6C5644; Wall:$81766A; Trim:$424A50; Accent:$E6AA43; Light:$FBE8C2; Ground:ffLane; Detail:wdScaffold)),
    ((Floor:$514844; Wall:$605452; Trim:$503928; Accent:$BA7A4E; Light:$FFD6A0; Ground:ffLane; Detail:wdRock),
     (Floor:$5A5149; Wall:$635E59; Trim:$444745; Accent:$BC914C; Light:$FFE8AF; Ground:ffLane; Detail:wdShutter)),
    ((Floor:$A3907C; Wall:$DFD7C9; Trim:$75604D; Accent:$8C9B82; Light:$FFF5E5; Ground:ffTiles; Detail:wdRoom),
     (Floor:$89715A; Wall:$C5B095; Trim:$5D493D; Accent:$A07B51; Light:$FBE7C5; Ground:ffRunner; Detail:wdRoom)),
    ((Floor:$98ACAE; Wall:$DDE9E9; Trim:$587881; Accent:$61A3AC; Light:$F4FDFF; Ground:ffTiles; Detail:wdClinic),
     (Floor:$A5B9A3; Wall:$E1E9D9; Trim:$687B60; Accent:$80A173; Light:$F8FFF0; Ground:ffLane; Detail:wdWard)),
    ((Floor:$8A7260; Wall:$BFA692; Trim:$593E32; Accent:$CAA06C; Light:$FFE4B5; Ground:ffTiles; Detail:wdShowcase),
     (Floor:$675448; Wall:$A68870; Trim:$503730; Accent:$953F4C; Light:$FFD9AB; Ground:ffRunner; Detail:wdRoom)));

procedure WallPanel(var Mesh: TMeshBuilder; const Finish: THallFinish;
  Plane, Center: Single; Side: Integer; TowardHall: Boolean = False);
var
  I: Integer;
  Edge, Inset: Cardinal;

  procedure Panel(Color: Cardinal; U0,U1,Y0,Y1,Depth: Single; Lit: Boolean = False);
  var
    Z: Single;
  begin
    if Side <> 0 then
      XFace(Mesh,Color,Plane-Side*Depth,Y0,Y1,Center+U0,Center+U1,Side < 0)
    else
    begin
      Z := Plane+Depth;
      if TowardHall then Z := Plane-Depth;
      ZFace(Mesh,Color,Center+U0,Center+U1,Y0,Y1,Z,TowardHall,1,Lit);
    end;
  end;

begin
  Edge := Shade(Finish.Trim,0.83);
  Inset := Shade(Finish.Wall,0.89);
  case Finish.Detail of
    wdOffice:
      begin
        Panel(Shade(Finish.Trim,0.92),-185,185,-495,341,1);
        Panel(Shade(Finish.Trim,1.21),-165,165,-455,327,2);
      end;
    wdShowcase:
      begin
        Panel(Edge,-230,230,-510,184,2);
        Panel(Finish.Accent,-217,217,-495,170,3);
        Panel(Shade(Finish.Trim,1.43),-202,202,-480,153,4);
        for I := 0 to 2 do
        begin
          Panel(Inset,-174+118*I,-84+118*I,-363,62,5);
          Panel(Finish.Accent,-152+118*I,-106+118*I,-255,-89,6);
        end;
        Panel(Finish.Light,-183,183,-463,-448,5,True);
      end;
    wdAtrium, wdPanorama:
      begin
        Panel(Edge,-352,352,-621,263,2);
        Panel(Shade(Finish.Accent,0.80),-337,337,-606,241,3);
        Panel($B7D5DC,-333,333,-601,-66,4);
        for I := -3 to 3 do
          Panel(Shade(Finish.Trim,1.26),I*89-37,I*89+35,-150-(I*I mod 5)*44,241,5);
        if Finish.Detail = wdAtrium then
        begin
          for I := -1 to 1 do
            Panel(Finish.Trim,I*217-9,I*217+9,-606,243,6);
          Panel(Finish.Trim,-338,338,85,100,6);
        end
        else
          Panel(Finish.Trim,-338,338,179,208,6);
      end;
    wdShutter:
      begin
        Panel(Edge,-304,304,-499,CabinFloor,2);
        Panel(Shade(Finish.Wall,0.74),-264,264,-452,CabinFloor-16,3);
        for I := 0 to 13 do
          Panel(Shade(Finish.Trim,1.14),-264,264,-421+I*59,-415+I*59,4);
        Panel(Finish.Accent,-303,303,-489,-464,4);
      end;
    wdConcrete:
      begin
        Panel(Shade(Finish.Wall,1.12),-312,312,-613,358,1);
        for I := 0 to 2 do
          Panel(Finish.Trim,-312,312,-321+I*288,-317+I*288,2);
        for I := -1 to 1 do
          Panel(Inset,I*195-12,I*195+12,-613,358,2.5);
        Panel(Finish.Trim,-188,188,-531,-442,3);
        Panel(Finish.Accent,-163,163,-511,-462,4);
      end;
    wdScaffold:
      begin
        Panel(Inset,-273,273,-619,CabinFloor,1);
        Panel(Finish.Trim,-270,-223,-616,CabinFloor,3);
        Panel(Finish.Trim,223,270,-616,CabinFloor,3);
        Panel(Finish.Trim,-270,270,-616,-564,3);
        Panel(Edge,-260,260,165,217,4);
        for I := 0 to 7 do
          Panel(Finish.Accent,-250+I*67,-217+I*67,165,217,5);
      end;
    wdRock:
      begin
        for I := 0 to 8 do
          Panel(Shade(Finish.Wall,0.69+(I mod 3)*0.11),-350+I*18,350-I*15,
            -620+I*96,-578+I*96,1);
        Panel(Finish.Trim,-307,-245,-684,CabinFloor,3);
        Panel(Finish.Trim,245,307,-684,CabinFloor,3);
        Panel(Shade(Finish.Trim,1.18),-307,307,-684,-611,4);
        Panel(Finish.Light,-60,60,-615,-579,3,True);
      end;
    wdRoom, wdClinic, wdWard:
      begin
        Panel(Edge,-228,228,-528,CabinFloor,1);
        Panel(Inset,-204,204,-507,CabinFloor-8,2);
        if Finish.Detail = wdRoom then
        begin
          Panel(Finish.Trim,-187,187,-488,CabinFloor-9,3);
          Panel(Shade(Finish.Trim,1.34),-156,156,-451,151,4);
          Panel(Finish.Accent,114,178,5,25,5);
        end
        else
        begin
          Panel(Finish.Accent,-182,182,132,192,3);
          if Finish.Detail = wdClinic then
          begin
            Panel(Shade(Finish.Accent,0.70),-145,145,-439,-126,3);
            Panel($B7D7DB,-137,137,-431,-134,4);
            Panel(Edge,-6,6,-431,-134,5);
          end
          else
          begin
            Panel(Finish.Trim,-172,-90,-421,-70,3);
            Panel($C1D3C6,-163,-99,-414,-77,4);
            Panel(Finish.Trim,107,172,-202,-180,4);
          end;
        end;
      end;
  end;
end;

procedure BuildFacade(var Mesh: TMeshBuilder; const A: TAppearance; const Finish: THallFinish;
  DoorHalf: Single);
const
  FacadeZ = DoorZ-38;
var
  Wall, Trim: Cardinal;
  Edge, PanelX, TrimZ: Single;
  Side: Integer;
begin
  Wall := Finish.Wall;
  Trim := Finish.Trim;
  TrimZ := FacadeZ-0.5;
  if Finish.Detail = wdOffice then
  begin
    Wall := Shade(A.Colors[crWall],1.35);
    if A.Era = eeReiwa then Wall := Shade(A.Colors[crWall],0.96);
    Trim := Shade(Wall,0.81);
    TrimZ := FacadeZ-1;
  end;
  Edge := DoorHalf+52;
  ZFace(Mesh,Wall,-HallSide,-Edge,HallCeiling,CabinFloor,FacadeZ,True);
  ZFace(Mesh,Wall,Edge,HallSide,HallCeiling,CabinFloor,FacadeZ,True);
  ZFace(Mesh,Wall,-Edge,Edge,HallCeiling,CabinCeiling,FacadeZ,True);
  ZFace(Mesh,Trim,-HallSide,-Edge,344,CabinFloor,TrimZ,True);
  ZFace(Mesh,Trim,Edge,HallSide,344,CabinFloor,TrimZ,True);
  if Finish.Detail = wdOffice then Exit;
  for Side := -1 to 1 do
  begin
    if Side = 0 then Continue;
    // 戸枠と扉脇の階数表示のスペースを残す。
    PanelX := Side*(HallSide-355);
    WallPanel(Mesh,Finish,FacadeZ,PanelX,0,True);
  end;
  ZFace(Mesh,Finish.Accent,-HallSide,HallSide,-684,-663,FacadeZ-1,True);
end;

procedure BuildHall(var Mesh: TMeshBuilder; const Finish: THallFinish; Accent: Cardinal);
var
  I, J, Side, X, Z, LightHalf: Integer;
  TrimOffset: Single;
begin
  YFace(Mesh,Finish.Floor,-HallSide,HallSide,CabinFloor,HallEnd,DoorZ);
  YFace(Mesh,Shade(Finish.Wall,0.80),-HallSide,HallSide,HallCeiling,HallEnd,DoorZ,True);
  case Finish.Ground of
    ffTiles:
      begin
        for I := -5 to 5 do
          YFace(Mesh,Shade(Finish.Floor,0.80),I*225-1,I*225+1,CabinFloor-1,HallEnd,DoorZ);
        for J := 1 to 22 do
        begin
          Z := DoorZ-J*225;
          YFace(Mesh,Shade(Finish.Floor,0.80),-HallSide,HallSide,CabinFloor-1,Z-1,Z+1);
        end;
      end;
    ffLane:
      for Side := -1 to 1 do
        if Side <> 0 then
        begin
          X := 475*Side;
          YFace(Mesh,Finish.Accent,X-12,X+12,CabinFloor-2,HallEnd,DoorZ);
          for J := 1 to 15 do
          begin
            Z := DoorZ-J*312;
            YFace(Mesh,Shade(Finish.Floor,0.79),X-175,X+175,CabinFloor-1,Z-3,Z+3);
          end;
        end;
    ffRunner:
      begin
        YFace(Mesh,Shade(Finish.Accent,0.67),-460,460,CabinFloor-1,HallEnd,DoorZ);
        for Side := -1 to 1 do
          if Side <> 0 then
            YFace(Mesh,Finish.Accent,Side*424-8,Side*424+8,CabinFloor-2,HallEnd,DoorZ);
      end;
  end;
  for Side := -1 to 1 do
  begin
    if Side = 0 then Continue;
    X := Side*HallSide;
    XFace(Mesh,Finish.Wall,X,HallCeiling,CabinFloor,HallEnd,DoorZ,Side < 0);
    TrimOffset := Side*0.5;
    if Finish.Detail = wdOffice then TrimOffset := Side;
    XFace(Mesh,Finish.Trim,X-TrimOffset,334,CabinFloor,HallEnd,DoorZ,Side < 0);
    if Finish.Detail in [wdRoom,wdClinic,wdWard,wdShowcase] then
      XFace(Mesh,Finish.Accent,X-TrimOffset,172,192,HallEnd,DoorZ,Side < 0);
    for J := 0 to 5 do
    begin
      // かごを向いて降車するときにも手前の区画が画角に入る。
      Z := DoorZ-405-J*835;
      if (Finish.Detail = wdOffice) and (J > 0) then Z := DoorZ-J*835;
      WallPanel(Mesh,Finish,X,Z,Side);
    end;
  end;
  LightHalf := 260;
  case Finish.Detail of
    wdAtrium, wdPanorama, wdClinic, wdWard: LightHalf := 510;
    wdConcrete, wdScaffold, wdRock: LightHalf := 126;
  end;
  for J := 0 to 7 do
  begin
    Z := -740-J*610;
    Box(Mesh,Finish.Trim,-LightHalf,LightHalf,HallCeiling,HallCeiling+18,Z-111,Z+111);
    YFace(Mesh,Finish.Light,-LightHalf+11,LightHalf-11,HallCeiling+19,Z-100,Z+100,True,True);
  end;
  ZFace(Mesh,Shade(Finish.Wall,0.89),-HallSide,HallSide,HallCeiling,CabinFloor,HallEnd,False);
  if Finish.Detail = wdOffice then
  begin
    Box(Mesh,Finish.Trim,-490,490,-556,-477,HallEnd+1,HallEnd+15);
    ZFace(Mesh,Accent,-379,379,-524,-509,HallEnd+16,False,1,True);
    Box(Mesh,Shade(Finish.Trim,0.77),-381,381,-441,CabinFloor,HallEnd+1,HallEnd+6);
    ZFace(Mesh,$7896A1,-329,-12,-395,322,HallEnd+7,False);
    ZFace(Mesh,$7896A1,12,329,-395,322,HallEnd+7,False);
  end
  else
    for I := -1 to 1 do
      WallPanel(Mesh,Finish,HallEnd,I*790,0);
end;

procedure BuildSurround(var Mesh: TMeshBuilder; Kind: TElevatorKind; const Finish: THallFinish);
var
  Extent, FloorY, CeilingY, I, Joint: Integer;
begin
  Extent := 6800;
  FloorY := CabinFloor+28;
  CeilingY := -783;
  if Kind in [ekGlass,ekConstruction,ekMine] then
  begin
    // 窓越しの眺望より遠くに囲いを置く。
    Extent := 15000;
    FloorY := 3040;
    CeilingY := -5200;
  end;
  YFace(Mesh,Finish.Floor,-Extent,Extent,FloorY,-Extent,Extent);
  YFace(Mesh,Shade(Finish.Wall,0.83),-Extent,Extent,CeilingY,-Extent,Extent,True);
  XFace(Mesh,Shade(Finish.Wall,0.92),-Extent,-5400,4200,-Extent,Extent,True);
  XFace(Mesh,Shade(Finish.Wall,0.92),Extent,-5400,4200,-Extent,Extent,False);
  ZFace(Mesh,Finish.Wall,-Extent,Extent,-5400,4200,Extent,True);
  ZFace(Mesh,Finish.Wall,-Extent,Extent,-5400,4200,-Extent,False);
  for I := -12 to 12 do
  begin
    Joint := 480*I;
    YFace(Mesh,Shade(Finish.Floor,0.92),Joint-2,Joint+2,FloorY-1,-Extent,Extent);
    YFace(Mesh,Shade(Finish.Floor,0.92),-Extent,Extent,FloorY-1,Joint-2,Joint+2);
  end;
  ZFace(Mesh,Finish.Trim,-Extent,Extent,FloorY-112,FloorY,Extent-2,True);
  ZFace(Mesh,Finish.Trim,-Extent,Extent,FloorY-112,FloorY,-Extent+2,False);
  XFace(Mesh,Finish.Trim,-Extent+2,FloorY-112,FloorY,-Extent,Extent,True);
  XFace(Mesh,Finish.Trim,Extent-2,FloorY-112,FloorY,-Extent,Extent,False);
end;

procedure MallDownlight(var Mesh: TMeshBuilder; X,Y,Z: Integer; Color: Cardinal);
const
  // 小さな埋め込み照明の八角形を X/Z 平面に置く。
  Rim: array[0..7,0..1] of Integer =
    ((18,0),(13,13),(0,18),(-13,13),(-18,0),(-13,-13),(0,-18),(13,-13));
var
  I, J: Integer;
  Center, Normal: TVec3;
begin
  Center := Vec(X,Y,Z);
  Normal := Vec(0,1,0);
  for I := 0 to High(Rim) do
  begin
    J := (I+1) mod Length(Rim);
    Mesh.Triangle(Color,Center,Vec(X+Rim[J,0],Y,Z+Rim[J,1]),
      Vec(X+Rim[I,0],Y,Z+Rim[I,1]),Normal,Normal,Normal,1,True);
  end;
end;

procedure BuildMallRailing(var Mesh: TMeshBuilder; AlongZ: Boolean; Edge,First,Last,FloorY: Integer);
const
  Metal = $E2E2D9;
  Glass = $C6DEDB;
var
  I, Steps: Integer;
  U0, U1, Top: Single;

  procedure Rail(U0,U1,Y0,Y1,Half: Single);
  begin
    if AlongZ then Box(Mesh,Metal,Edge-Half,Edge+Half,Y0,Y1,U0,U1)
    else Box(Mesh,Metal,U0,U1,Y0,Y1,Edge-Half,Edge+Half);
  end;

begin
  Top := FloorY-420;
  Rail(First,Last,Top,Top+19,14);
  Rail(First,Last,FloorY-38,FloorY-20,8);
  Steps := Max(1,(Last-First+360) div 430);
  for I := 0 to Steps do
  begin
    U0 := First+(Last-First)*I/Steps;
    Rail(U0-6,U0+6,Top+19,FloorY,10);
    if I = Steps then Break;
    U1 := First+(Last-First)*(I+1)/Steps;
    if AlongZ then
    begin
      XFace(Mesh,Glass,Edge,Top+19,FloorY-38,U0+6,U1-6,True,0.15);
      XFace(Mesh,Glass,Edge,Top+19,FloorY-38,U0+6,U1-6,False,0.15);
    end
    else
    begin
      ZFace(Mesh,Glass,U0+6,U1-6,Top+19,FloorY-38,Edge,True,0.15);
      ZFace(Mesh,Glass,U0+6,U1-6,Top+19,FloorY-38,Edge,False,0.15);
    end;
  end;
end;

procedure BuildMallShop(var Mesh: TMeshBuilder; FrontX,Z0,Z1,FloorY,Direction,Style: Integer;
  Furnished: Boolean);
const
  ShopDepth = 655;
  Timber: array[0..2] of Cardinal = ($B78954,$936B48,$C0996C);
  Signs: array[0..2] of Cardinal = ($315B51,$8D4645,$3B586A);
  Fabrics: array[0..7] of Cardinal =
    ($243849,$638094,$D9BE97,$EDE1C4,$675653,$AD6053,$8A9B7E,$52717D);
var
  I, U, Middle, Ceiling, LampX: Integer;
  Wood: Cardinal;

  function AtDepth(Depth: Integer): Integer;
  begin
    Result := FrontX-Direction*Depth;
  end;

  procedure ShopBox(Color: Cardinal; D0,D1,Y0,Y1,U0,U1: Integer);
  begin
    if Direction > 0 then Box(Mesh,Color,AtDepth(D1),AtDepth(D0),Y0,Y1,U0,U1)
    else Box(Mesh,Color,AtDepth(D0),AtDepth(D1),Y0,Y1,U0,U1);
  end;

  procedure StoreFace(Color: Cardinal; Depth,Y0,Y1,U0,U1: Integer; Opacity: Single = 1);
  begin
    XFace(Mesh,Color,AtDepth(Depth),Y0,Y1,U0,U1,Direction > 0,Opacity);
  end;

  procedure DisplayGarment(Depth, U: Integer; Color: Cardinal);
  var
    Front, Shoulder, Hem: Integer;
    A,B,C,D: TVec3;

    procedure Sleeve(U0,U1,EndU0,EndU1: Integer);
    begin
      A := Vec(Front,Shoulder,U0);
      B := Vec(Front,Shoulder+104,EndU0);
      C := Vec(Front,Shoulder+104,EndU1);
      D := Vec(Front,Shoulder,U1);
      if Direction > 0 then Mesh.Face(Shade(Color,0.87),A,B,C,D)
      else Mesh.Face(Shade(Color,0.87),A,D,C,B);
    end;

  begin
    Shoulder := FloorY-434;
    Hem := FloorY-228;
    Front := AtDepth(Depth-21);
    ShopBox($5A5140,Depth-3,Depth+4,Shoulder-23,Hem+148,U-4,U+4);
    ShopBox($887458,Depth-42,Depth+48,Hem+132,Hem+157,U-67,U+67);
    ShopBox(Color,Depth-21,Depth+22,Shoulder,Hem,U-40,U+40);
    Sleeve(U-40,U-21,U-78,U-40);
    Sleeve(U+21,U+40,U+40,U+78);
    StoreFace(Shade(Color,1.20),Depth-22,Shoulder+15,Shoulder+23,U-16,U+16);
    StoreFace(Shade(Color,0.79),Depth-22,Shoulder+26,Hem-8,U-2,U+2);
  end;

begin
  Wood := Timber[Style];
  Ceiling := FloorY-890;
  Middle := (Z0+Z1) div 2;
  // 開いた入口と両側のショーウィンドウの奥に店内を作る。
  ShopBox($D6B788,2,ShopDepth,FloorY,FloorY+20,Z0,Z1);
  ShopBox(Shade(Wood,0.84),2,ShopDepth,Ceiling-32,Ceiling,Z0,Z1);
  ShopBox(Shade(Wood,0.88),ShopDepth-12,ShopDepth,Ceiling,FloorY,Z0,Z1);
  ShopBox(Shade(Wood,0.83),2,ShopDepth,Ceiling,FloorY,Z0,Z0+38);
  ShopBox(Shade(Wood,0.83),2,ShopDepth,Ceiling,FloorY,Z1-38,Z1);
  ShopBox(Wood,-22,54,Ceiling-82,Ceiling+91,Z0,Z1);
  ShopBox(Shade(Wood,1.12),-22,48,Ceiling+91,FloorY,Z0,Z0+48);
  ShopBox(Shade(Wood,1.12),-22,48,Ceiling+91,FloorY,Z1-48,Z1);
  ShopBox($E7D0AB,-24,14,Ceiling+51,Ceiling+61,Z0+42,Z1-42);
  ShopBox(Signs[Style],-35,-23,Ceiling-56,Ceiling+27,Middle-151,Middle+151);
  for I := 1 to 3 do
    StoreFace($FFF0C8,-36,Ceiling-36,Ceiling+7,Middle-119+I*53,Middle-99+I*53);

  for I := 0 to 2 do
  begin
    U := Z0+166+I*((Z1-Z0-332) div 2);
    LampX := AtDepth(133);
    MallDownlight(Mesh,LampX,Ceiling+1,U,$FFF0CE);
    MallDownlight(Mesh,AtDepth(464),Ceiling+1,U,$FFE5B7);
    ShopBox(Shade(Wood,1.26),415,493,Ceiling+1,Ceiling+23,U-140,U+140);
  end;

  if Furnished then
  begin
    // 奥にハンガーラックを置き、手前には木製の陳列台を並べる。
    ShopBox($40372E,427,445,FloorY-438,FloorY-424,Z0+105,Z1-105);
    ShopBox($40372E,427,445,FloorY-438,FloorY,Z0+105,Z0+122);
    ShopBox($40372E,427,445,FloorY-438,FloorY,Z1-122,Z1-105);
    for I := 0 to 10 do
    begin
      U := Z0+151+I*((Z1-Z0-302) div 10);
      ShopBox(Fabrics[(I+Style*3) mod Length(Fabrics)],409,469,
        FloorY-412,FloorY-210+(I mod 3)*28,U-27,U+27);
    end;
    ShopBox(Shade(Wood,1.06),122,287,FloorY-113,FloorY,Z0+93,Z0+319);
    ShopBox(Shade(Wood,1.06),122,287,FloorY-113,FloorY,Z1-319,Z1-93);
    for I := 0 to 2 do
    begin
      U := Z0+122+I*62;
      ShopBox(Fabrics[(I+Style) mod Length(Fabrics)],151,254,FloorY-144-I*11,FloorY-113,U,U+48);
      U := Z1-170-I*62;
      ShopBox(Fabrics[6-I],151,254,FloorY-146+I*7,FloorY-113,U,U+48);
    end;
    DisplayGarment(93,Z0+193,Fabrics[(Style+4) mod Length(Fabrics)]);
    DisplayGarment(103,Z1-196,Fabrics[(Style+1) mod Length(Fabrics)]);
    for I := 0 to 5 do
      ShopBox(Shade(Wood,1.17+(I mod 2)*0.15),70+I*60,98+I*60,
        Ceiling,Ceiling+19,Z0+67,Z1-67);
  end;
  StoreFace($D4DFDB,15,Ceiling+92,FloorY-6,Z0+48,Middle-228,0.11);
  StoreFace($D4DFDB,15,Ceiling+92,FloorY-6,Middle+228,Z1-48,0.11);
  ShopBox(Shade(Wood,0.9),7,22,Ceiling+92,FloorY,Middle-235,Middle-221);
  ShopBox(Shade(Wood,0.9),7,22,Ceiling+92,FloorY,Middle+221,Middle+235);
end;

procedure BuildMallLanding(var Facade, Hall, Surround: TMeshBuilder; const Finish: THallFinish;
  DoorHalf: Single);
const
  FacadeZ = DoorZ-38;
  AisleStep = 158;
  TileLength = 254;
  BridgeStart = MallEnd+132;
  BridgeEnd = MallEnd+790;
  ReturnZ = DoorZ+96;
var
  I, J, Level, FloorY, Z0,Z1, X0,X1, LampZ: Integer;
  Edge: Single;
  Tile: Cardinal;
begin
  Edge := DoorHalf+52;
  ZFace(Facade,Finish.Wall,MallStoreFront,-Edge,HallCeiling,CabinFloor,FacadeZ,True);
  ZFace(Facade,Finish.Wall,Edge,MallAtriumEdge,HallCeiling,CabinFloor,FacadeZ,True);
  ZFace(Facade,Finish.Wall,-Edge,Edge,HallCeiling,CabinCeiling,FacadeZ,True);
  ZFace(Facade,Shade(Finish.Wall,0.89),MallStoreFront,MallAtriumEdge,-677,-665,FacadeZ-1,True);
  for I := 0 to 3 do
  begin
    FloorY := -376+I*210;
    ZFace(Facade,Shade(Finish.Wall,0.88),MallStoreFront,-Edge,FloorY,FloorY+3,FacadeZ-1,True);
    ZFace(Facade,Shade(Finish.Wall,0.88),Edge,MallAtriumEdge,FloorY,FloorY+3,FacadeZ-1,True);
  end;
  Box(Facade,$AC825E,MallStoreFront+37,MallStoreFront+73,HallCeiling,CabinFloor,FacadeZ-17,DoorZ);
  Box(Facade,Finish.Wall,MallAtriumEdge-27,MallAtriumEdge+12,HallCeiling,CabinFloor,FacadeZ-25,DoorZ);

  // 手前の通路は暖色の目地と、写真のグレーがかった青緑のアクセントタイルで敷き分ける。
  YFace(Hall,Shade(Finish.Floor,0.84),MallStoreFront,MallAtriumEdge,CabinFloor,MallEnd,DoorZ);
  for J := 0 to (DoorZ-MallEnd) div TileLength do
  begin
    Z1 := DoorZ-J*TileLength;
    Z0 := Max(MallEnd,Z1-TileLength);
    for I := 0 to 7 do
    begin
      X0 := MallStoreFront+I*AisleStep;
      X1 := X0+AisleStep;
      Tile := Shade(Finish.Floor,0.963+((I*11+J*3) mod 7)*0.011);
      if (((I in [2,3]) and (J mod 7 = 2)) or ((I in [5,6]) and (J mod 7 = 5))) then
        Tile := Finish.Accent;
      YFace(Hall,Tile,X0+1,X1-1,CabinFloor-1,Z0+1,Z1-1);
    end;
  end;
  YFace(Hall,$E0D0B5,MallStoreFront,MallStoreFront+74,CabinFloor-2,MallEnd,DoorZ);
  YFace(Hall,$DED5C4,MallAtriumEdge-59,MallAtriumEdge,CabinFloor-2,MallEnd,DoorZ);

  // かごから続く通路の片側を開け、下階と向かいの回廊が見えるようにする。
  Box(Hall,Finish.Wall,MallStoreFront-790,MallAtriumEdge,HallCeiling-110,HallCeiling,MallEnd,DoorZ);
  XFace(Hall,Finish.Wall,MallStoreFront,HallCeiling,CabinFloor-972,MallEnd,DoorZ,True);
  Box(Hall,Finish.Wall,MallStoreFront,MallAtriumEdge,CabinFloor+1,CabinFloor+106,MallEnd,DoorZ);
  Box(Hall,Finish.Wall,MallAtriumEdge,MallFarEdge,CabinFloor,CabinFloor+106,BridgeStart,BridgeEnd);
  BuildMallRailing(Hall,True,MallAtriumEdge,BridgeEnd,DoorZ,CabinFloor);
  BuildMallRailing(Hall,False,BridgeEnd,MallAtriumEdge,MallFarEdge,CabinFloor);
  Box(Hall,Finish.Wall,MallStoreFront-790,MallFarStore+790,MallLowerFloor,MallLowerFloor+48,MallEnd,DoorZ);
  for Level := -1 to 1 do
  begin
    FloorY := CabinFloor+Level*MallLevelHeight;
    if Level <> 1 then
    begin
      Box(Hall,Finish.Wall,MallFarEdge,MallFarStore+660,FloorY,FloorY+106,MallEnd,DoorZ);
      BuildMallRailing(Hall,True,MallFarEdge,BridgeEnd,DoorZ,FloorY);
    end;
    for I := 0 to 4 do
    begin
      Z1 := DoorZ-54-I*1094;
      Z0 := Z1-1094;
      BuildMallShop(Hall,MallFarStore,Z0,Z1,FloorY,-1,(I+Level+1) mod 3,Level = 0);
      if Level <> -1 then
        BuildMallShop(Hall,MallStoreFront,Z0,Z1,FloorY,1,(I+1) mod 3,Level = 0);
    end;
  end;

  // 奥の正面に店舗と階の帯を見せ、吹き抜けの天井は採光窓で明るくする。
  ZFace(Hall,Shade(Finish.Wall,0.94),MallStoreFront-790,MallFarStore+790,MallRoof,
    MallLowerFloor,MallEnd,False);
  ZFace(Hall,Shade(Finish.Wall,0.97),MallAtriumEdge,MallFarStore+790,MallRoof,
    MallLowerFloor,ReturnZ,True);
  for Level := -1 to 1 do
  begin
    FloorY := CabinFloor+Level*MallLevelHeight;
    ZFace(Hall,Finish.Wall,MallAtriumEdge,MallFarStore+790,FloorY-45,FloorY+74,ReturnZ-5,True);
    for I := 0 to 3 do
    begin
      X0 := MallAtriumEdge+114+I*689;
      X1 := X0+582;
      ZFace(Hall,Finish.Trim,X0,X1,FloorY-866,FloorY-112,ReturnZ-3,True);
      ZFace(Hall,$BBCFD1,X0+18,X1-18,FloorY-849,FloorY-128,ReturnZ-6,True);
      ZFace(Hall,$D9E6E5,X0+19,X1-19,FloorY-848,FloorY-650,ReturnZ-7,True);
      ZFace(Hall,Finish.Wall,X0+278,X0+304,FloorY-850,FloorY-127,ReturnZ-8,True);
    end;
  end;
  XFace(Hall,Shade(Finish.Wall,0.91),MallFarStore+670,MallRoof,MallLowerFloor,MallEnd,DoorZ,False);
  XFace(Hall,Shade(Finish.Wall,0.92),MallStoreFront-685,MallRoof,MallLowerFloor,MallEnd,DoorZ,True);
  ZFace(Hall,Finish.Wall,MallStoreFront,MallFarStore,MallUpperFloor,MallUpperFloor+106,MallEnd+44,False);
  ZFace(Hall,Finish.Wall,MallStoreFront,MallFarStore,CabinFloor,CabinFloor+106,MallEnd+44,False);
  for I := 0 to 5 do
  begin
    X0 := MallStoreFront+I*629;
    X1 := X0+584;
    Box(Hall,$A3825E,X0,X1,CabinFloor-807,CabinFloor-39,MallEnd+15,MallEnd+146);
    ZFace(Hall,$ECCE9D,X0+25,X1-25,CabinFloor-673,CabinFloor-54,MallEnd+147,False);
    ZFace(Hall,$8B6850,X0+56,X1-56,CabinFloor-378,CabinFloor-68,MallEnd+148,False);
    ZFace(Hall,$F7DFAB,X0+108,X1-108,CabinFloor-763,CabinFloor-710,MallEnd+148,False,1,True);
    ZFace(Hall,$AFCDD3,X0+16,X1-16,MallUpperFloor-888,MallUpperFloor-133,MallEnd+9,False);
  end;
  YFace(Hall,$DDE9E8,MallStoreFront-790,MallFarStore+790,MallRoof,MallEnd,DoorZ,True);
  for I := 0 to 10 do
  begin
    LampZ := DoorZ-205-I*499;
    Box(Hall,Finish.Wall,MallAtriumEdge,MallFarEdge,MallRoof,MallRoof+72,LampZ-28,LampZ+28);
    MallDownlight(Hall,MallAtriumEdge-102,HallCeiling+1,LampZ,Finish.Light);
    MallDownlight(Hall,MallStoreFront+115,HallCeiling+1,LampZ,Finish.Light);
  end;
  Box(Hall,Finish.Wall,MallAtriumEdge-24,MallAtriumEdge+24,HallCeiling-66,HallCeiling+64,MallEnd,DoorZ);
  Box(Hall,Finish.Wall,MallFarEdge-24,MallFarEdge+24,MallRoof,MallRoof+84,MallEnd,DoorZ);

  // 立ち絵の広い画角を、床の開口より低い位置にある外周で覆う。
  YFace(Surround,Finish.Floor,-2600,4400,MallLowerFloor+50,MallEnd-200,3500);
  YFace(Surround,Finish.Floor,-2600,4400,CabinFloor+26,DoorZ,3500);
  YFace(Surround,Shade(Finish.Wall,0.9),-2600,4400,MallRoof-120,MallEnd-200,3500,True);
  XFace(Surround,Finish.Wall,-2600,MallRoof-120,MallLowerFloor+50,MallEnd-200,3500,True);
  XFace(Surround,Finish.Wall,4400,MallRoof-120,MallLowerFloor+50,MallEnd-200,3500,False);
  ZFace(Surround,Finish.Wall,-2600,4400,MallRoof-120,MallLowerFloor+50,MallEnd-200,False);
  ZFace(Surround,Finish.Wall,-2600,4400,MallRoof-120,MallLowerFloor+50,3500,True);
end;

procedure BuildLanding(var Facade, Hall, Surround: TMeshBuilder; const A: TAppearance;
  Variant: THallVariant; DoorHalf: Single);
var
  Finish: THallFinish;
begin
  Finish := Finishes[A.Kind,Variant];
  if (Finish.Detail = wdOffice) and (A.Era <= eeEarlyShowa) then
  begin
    Finish.Floor := $8F7C66;
    Finish.Wall := $BAA98D;
    Finish.Trim := $725646;
  end;
  Facade.Clear;
  Hall.Clear;
  Surround.Clear;
  if Finish.Detail = wdMall then
    BuildMallLanding(Facade,Hall,Surround,Finish,DoorHalf)
  else
  begin
    BuildFacade(Facade,A,Finish,DoorHalf);
    BuildHall(Hall,Finish,A.Colors[crAccent]);
    BuildSurround(Surround,A.Kind,Finish);
  end;
end;

end.
