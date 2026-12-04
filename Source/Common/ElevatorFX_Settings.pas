unit ElevatorFX_Settings;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 表現モード、時間設定、エレベーターの年代・種類別外観を定義する。

interface

type
  TPerformance = (pfFirstPerson, pfFrontSprite, pfBackSprite);
  TElevatorEra = (eeMeiji, eeEarlyShowa, eeMidShowa, eeLateShowa, eeHeisei, eeReiwa, eeFuture);
  TElevatorKind = (ekStandard, ekGlass, ekFreight, ekConstruction, ekMine,
    ekHome, ekHospital, ekHotel);
  TLandingStage = (lsDeparture, lsArrival);
  THallVariant = (hvFirst, hvSecond);
  TDoorStyle = (dsCenter, dsSingle, dsMulti, dsLattice, dsGlass, dsFreight);
  TIndicatorStyle = (isNeedle, isLamps, isSegment, isDots, isLCD, isFuture);
  TPanelStyle = (psMechanical, psMetal, psTouch);
  TColorRole = (crDoor, crWall, crFloor, crAccent);
  TModelColors = array[TColorRole] of Cardinal;
  TTiming = (tmWait, tmOpen, tmBoard, tmTurn, tmClose, tmTravel, tmArrival, tmExit);

  TTrackDefinition = record
    Name: PWideChar;
    Initial, Minimum, Maximum, Step: Double;
  end;

  TAppearance = record
    Era: TElevatorEra;
    Kind: TElevatorKind;
    Door: TDoorStyle;
    Indicator: TIndicatorStyle;
    Panel: TPanelStyle;
    Colors: TModelColors; // $RRGGBB
    function SameAs(const Other: TAppearance): Boolean;
  end;

  TFxSettings = record
    Performance: TPerformance;
    Appearance: TAppearance;
    FromFloor, ToFloor: Integer;
    Timing: array[TTiming] of Double;
    Hall: Boolean;
    HallVariants: array[TLandingStage] of THallVariant;
    EyeHeight, WalkingBob, GazeX, GazeY, GazePeriod, SoundVolume: Double;
  end;

const
  ERA_NAMES: array[TElevatorEra] of PWideChar = ('明治・大正風', '昭和初期風',
    '昭和中期風', '昭和後期風', '平成風', '令和風', '近未来風');
  KIND_NAMES: array[TElevatorKind] of PWideChar = ('標準', '展望・ガラス張り',
    '貨物用', '工事用カゴ式', '鉱山用カゴ式', '住宅用', '寝台用', 'ホテル用');
  HALL_NAMES: array[TElevatorKind,THallVariant] of PWideChar = (
    ('オフィスの乗り場', '商業施設の通路'),
    ('吹き抜けロビー', '展望フロア'),
    ('倉庫の通路', '荷さばき場'),
    ('コンクリートの工事階', '足場の乗り場'),
    ('坑道の乗り場', '坑内の積み込み場'),
    ('集合住宅の廊下', '住宅の玄関ホール'),
    ('外来の廊下', '病棟の廊下'),
    ('ホテルのロビー', '客室階の廊下'));
  DOOR_NAMES: array[TDoorStyle] of PWideChar = ('中央開き', '片開き', '多枚扉',
    '蛇腹格子扉', 'ガラス扉', '貨物用扉');
  INDICATOR_NAMES: array[TIndicatorStyle] of PWideChar = ('針式', '階数別ランプ式',
    '7セグメント式', 'ドットマトリクス式', '液晶風', '近未来風');
  TRACK_TIMING: array[TTiming] of TTrackDefinition = (
    (Name:'開始待機時間'; Initial:0.35; Minimum:0; Maximum:600; Step:0.01),
    (Name:'扉開時間'; Initial:0.90; Minimum:0; Maximum:600; Step:0.01),
    (Name:'乗車時間'; Initial:2.10; Minimum:0; Maximum:600; Step:0.01),
    (Name:'方向転換時間'; Initial:0.70; Minimum:0; Maximum:600; Step:0.01),
    (Name:'扉閉時間'; Initial:0.90; Minimum:0; Maximum:600; Step:0.01),
    (Name:'移動時間'; Initial:3.20; Minimum:0; Maximum:600; Step:0.01),
    (Name:'到着後待機時間'; Initial:0.35; Minimum:0; Maximum:600; Step:0.01),
    (Name:'降車時間'; Initial:2.15; Minimum:0; Maximum:600; Step:0.01));

  DefaultEyeHeight = 1.59; // メートル
  DefaultWalkingBob = 1.0;
  DefaultGazeX = 0.05;
  DefaultGazeY = 0.02;
  DefaultGazePeriod = 8.0;
  DefaultSoundVolume = 35.0;

// SYNC_Elevator のプリセットを基に、年代と種類ごとの外観を返す。
function PresetAppearance(Era: TElevatorEra; Kind: TElevatorKind): TAppearance;
function Limited(Value, Minimum, Maximum, Initial: Double): Double;

implementation

uses System.Math, System.SysUtils;

const
  ERA_COLORS: array[TElevatorEra] of TModelColors = (
    ($735037, $AD8252, $332520, $FFDC94),
    ($4F484B, $A88552, $443638, $FFD491),
    ($6B8583, $BBC4B8, $495957, $FFC06E),
    ($9DA2AA, $6B7781, $45494F, $F59064),
    ($A5AEB7, $4C5D70, $3B4A53, $F18F4D),
    ($D9DBDC, $BDC0C2, $55585C, $8ADEFA),
    ($344758, $233D52, $1D3142, $56FFE3));
  ERA_DOORS: array[TElevatorEra] of TDoorStyle =
    (dsLattice, dsSingle, dsMulti, dsCenter, dsCenter, dsCenter, dsMulti);
  ERA_INDICATORS: array[TElevatorEra] of TIndicatorStyle =
    (isNeedle, isNeedle, isLamps, isSegment, isDots, isLCD, isFuture);
  ERA_PANELS: array[TElevatorEra] of TPanelStyle =
    (psMechanical, psMechanical, psMechanical, psMetal, psMetal, psTouch, psTouch);

function TAppearance.SameAs(const Other: TAppearance): Boolean;
begin
  Result := (Era = Other.Era) and (Kind = Other.Kind) and (Door = Other.Door) and
    (Indicator = Other.Indicator) and (Panel = Other.Panel) and
    CompareMem(@Colors, @Other.Colors, SizeOf(Colors));
end;

function Limited(Value, Minimum, Maximum, Initial: Double): Double;
begin
  if IsNan(Value) or IsInfinite(Value) then Exit(Initial);
  Result := EnsureRange(Value, Minimum, Maximum);
end;

function PresetAppearance(Era: TElevatorEra; Kind: TElevatorKind): TAppearance;
begin
  Result.Era := Era;
  Result.Kind := Kind;
  Result.Door := ERA_DOORS[Era];
  Result.Indicator := ERA_INDICATORS[Era];
  Result.Panel := ERA_PANELS[Era];
  Result.Colors := ERA_COLORS[Era];
  case Kind of
    ekGlass: Result.Door := dsCenter;
    ekFreight:
      begin
        Result.Door := dsFreight;
        Result.Panel := psMetal;
        Result.Colors[crDoor] := $737D81;
        Result.Colors[crFloor] := $38434A;
      end;
    ekConstruction:
      begin
        Result.Door := dsLattice;
        Result.Panel := psMechanical;
        Result.Colors[crDoor] := $DFA43F;
        Result.Colors[crWall] := $30363A;
      end;
    ekMine:
      begin
        Result.Door := dsLattice;
        Result.Panel := psMechanical;
        Result.Colors[crDoor] := $926649;
        Result.Colors[crWall] := $372B27;
        Result.Colors[crFloor] := $3E3631;
      end;
    ekHome:
      begin
        Result.Door := dsSingle;
        Result.Colors[crDoor] := $BDAF9D;
        Result.Colors[crWall] := $C9A784;
        Result.Colors[crFloor] := $796651;
      end;
    ekHospital:
      begin
        Result.Door := dsMulti;
        Result.Colors[crDoor] := $B8CFD0;
        Result.Colors[crWall] := $E0EBE7;
        Result.Colors[crFloor] := $728B8C;
      end;
    ekHotel:
      begin
        Result.Colors[crDoor] := $C8A871;
        Result.Colors[crWall] := $86664F;
        Result.Colors[crFloor] := $51413E;
        Result.Colors[crAccent] := $FFDB94;
      end;
  end;
end;

end.
