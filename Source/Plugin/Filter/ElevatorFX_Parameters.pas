unit ElevatorFX_Parameters;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// ホスト項目の登録と、現在フレームの設定の取得を担当する。

interface

uses ElevatorFX_Settings;

// 項目本体と選択肢は DLL が保持する。
procedure RegisterFxParameters;
function ReadFxSettings: TFxSettings;

implementation

uses System.Math, AviUtl2FilterTypes, PluginFilterTable, Motion_Gaze;

const
  ModeName = '視点';
  KindName = '種類';
  ColorCheckName = 'プリセット配色を使う';
  AutoAppearance = 'プリセットに合わせる';
  LandingNames: array[TLandingStage] of string = ('フロア前', 'フロア後');
  ModeOptions: array[0..3] of TFILTER_ITEM_SELECT_ITEM = (
    (Name:'一人称'; Value:Ord(pfFirstPerson)), (Name:'正面'; Value:Ord(pfFrontSprite)),
    (Name:'背面'; Value:Ord(pfBackSprite)), (Name:nil; Value:0));
  ColorNames: array[TColorRole] of PWideChar = ('扉・金属部', 'かご内壁', 'かご床', '表示・アクセント');

var
  ModeItem, EraItem, KindItem, DoorItem, IndicatorItem: TFILTER_ITEM_SELECT;
  EraOptions: array[0..Ord(High(TElevatorEra))+1] of TFILTER_ITEM_SELECT_ITEM;
  KindOptions: array[0..Ord(High(TElevatorKind))+1] of TFILTER_ITEM_SELECT_ITEM;
  DoorOptions: array[0..Ord(High(TDoorStyle))+2] of TFILTER_ITEM_SELECT_ITEM;
  IndicatorOptions: array[0..Ord(High(TIndicatorStyle))+2] of TFILTER_ITEM_SELECT_ITEM;
  Hall, UseColors: TFILTER_ITEM_CHECK;
  HallItems: array[TElevatorKind,TLandingStage] of TFILTER_ITEM_SELECT;
  HallItemNames: array[TElevatorKind,TLandingStage] of string;
  HallOptions: array[TElevatorKind,0..Ord(High(THallVariant))+1] of TFILTER_ITEM_SELECT_ITEM;
  HideHall: array[TElevatorKind,TLandingStage] of TFILTER_ITEM_HIDE_RULE;
  Colors: array[TColorRole] of TFILTER_ITEM_COLOR;
  HideColor: array[TColorRole] of TFILTER_ITEM_HIDE_RULE;
  Timing: array[TTiming] of TFILTER_ITEM_TRACK;
  FromFloor, ToFloor, EyeHeight, Bob, GazeX, GazeY, GazePeriod, Volume: TFILTER_ITEM_TRACK;
  TimingGroup, PovGroup, ModelGroup, SoundGroup: TFILTER_ITEM_GROUP;
  HidePov: TFILTER_ITEM_HIDE_RULE;

procedure Options(const Names: array of PWideChar; var Items: array of TFILTER_ITEM_SELECT_ITEM;
  WithAuto: Boolean = False);
var
  Offset,I: Integer;
begin
  Offset := Ord(WithAuto);
  if WithAuto then
  begin
    Items[0].Name := AutoAppearance;
    Items[0].Value := -1;
  end;
  for I := 0 to High(Names) do
  begin
    Items[I+Offset].Name := Names[I];
    Items[I+Offset].Value := I;
  end;
  Items[High(Items)] := Default(TFILTER_ITEM_SELECT_ITEM);
end;

procedure RegisterFxParameters;
var
  A: TAppearance;
  Role: TColorRole;
  Stage: TTiming;
  Kind: TElevatorKind;
  Landing: TLandingStage;
begin
  A := PresetAppearance(eeReiwa,ekStandard);
  Options(ERA_NAMES,EraOptions);
  Options(KIND_NAMES,KindOptions);
  Options(DOOR_NAMES,DoorOptions,True);
  Options(INDICATOR_NAMES,IndicatorOptions,True);
  AddSelect(ModeItem,ModeName,Ord(pfFirstPerson),@ModeOptions[0]);
  AddSelect(KindItem,KindName,Ord(ekStandard),@KindOptions[0]);
  AddTrack(FromFloor,'乗車階',1,-99,99,1);
  AddTrack(ToFloor,'目的階',6,-99,99,1);

  AddGroup(TimingGroup,'演出時間（秒）',0);
  for Stage := Low(TTiming) to High(TTiming) do
    with TRACK_TIMING[Stage] do AddTrack(Timing[Stage],Name,Initial,Minimum,Maximum,Step);

  AddGroup(ModelGroup,'エレベーターと背景',0);
  AddSelect(EraItem,'年代',Ord(eeReiwa),@EraOptions[0]);
  AddSelect(DoorItem,'扉の方式',-1,@DoorOptions[0]);
  AddSelect(IndicatorItem,'階数表示',-1,@IndicatorOptions[0]);
  AddCheck(Hall,'ホール背景を描画',1);
  for Kind := Low(TElevatorKind) to High(TElevatorKind) do
  begin
    Options(HALL_NAMES[Kind],HallOptions[Kind]);
    for Landing := Low(TLandingStage) to High(TLandingStage) do
    begin
      // ホストは名前で設定を保存する。種類ごとに固有の名前を保持する。
      HallItemNames[Kind,Landing] := LandingNames[Landing];
      if Kind <> ekStandard then
        HallItemNames[Kind,Landing] := HallItemNames[Kind,Landing]+'（'+KIND_NAMES[Kind]+'）';
      AddSelect(HallItems[Kind,Landing],PWideChar(HallItemNames[Kind,Landing]),
        Ord(hvFirst),@HallOptions[Kind,0]);
      AddHideRule(HideHall[Kind,Landing],HallItems[Kind,Landing].Name,KindName,1,Ord(Kind));
    end;
  end;
  AddCheck(UseColors,ColorCheckName,1);
  for Role := Low(TColorRole) to High(TColorRole) do
  begin
    AddColor(Colors[Role],ColorNames[Role],Byte(A.Colors[Role] and 255),
      Byte((A.Colors[Role] shr 8) and 255),Byte(A.Colors[Role] shr 16));
    AddHideRule(HideColor[Role],Colors[Role].Name,ColorCheckName,0,1);
  end;

  AddGroup(PovGroup,'一人称のカメラ',0);
  AddTrack(EyeHeight,'視点の高さ（m）',DefaultEyeHeight,0.75,2.15,0.01);
  AddTrack(Bob,'歩行時の上下動',DefaultWalkingBob,0,3,0.01);
  AddTrack(GazeX,'視線変動X',ElevatorFX_Settings.DefaultGazeX,0,MaxGazeAngleX,0.01);
  AddTrack(GazeY,'視線変動Y',ElevatorFX_Settings.DefaultGazeY,0,MaxGazeAngleY,0.01);
  AddTrack(GazePeriod,'視線変動周期（秒）',ElevatorFX_Settings.DefaultGazePeriod,
    MinGazePeriod,MaxGazePeriod,0.01);
  AddHideRule(HidePov,PovGroup.Name,ModeName,1,Ord(pfFirstPerson));

  AddGroup(SoundGroup,'効果音',0);
  AddTrack(Volume,'音量',DefaultSoundVolume,0,100,0.01);
end;

function ReadFxSettings: TFxSettings;
var
  Role: TColorRole;
  Stage: TTiming;
  Era: TElevatorEra;
  Kind: TElevatorKind;
  Landing: TLandingStage;
  VariantValue: Integer;

  function ReadTrack(const Item: TFILTER_ITEM_TRACK; Initial: Double): Double;
  begin
    Result := Limited(Item.Value,Item.S,Item.E,Initial);
  end;

begin
  Result.Performance := TPerformance(EnsureRange(ModeItem.Value,0,Ord(High(TPerformance))));
  Era := TElevatorEra(EnsureRange(EraItem.Value,0,Ord(High(TElevatorEra))));
  Kind := TElevatorKind(EnsureRange(KindItem.Value,0,Ord(High(TElevatorKind))));
  Result.Appearance := PresetAppearance(Era,Kind);
  if InRange(DoorItem.Value,0,Ord(High(TDoorStyle))) then Result.Appearance.Door := TDoorStyle(DoorItem.Value);
  if InRange(IndicatorItem.Value,0,Ord(High(TIndicatorStyle))) then
    Result.Appearance.Indicator := TIndicatorStyle(IndicatorItem.Value);
  if UseColors.Value = 0 then
    for Role := Low(TColorRole) to High(TColorRole) do
      with Colors[Role] do
        Result.Appearance.Colors[Role] := (Cardinal(R) shl 16) or (Cardinal(G) shl 8) or B;
  Result.FromFloor := Round(ReadTrack(FromFloor,1));
  Result.ToFloor := Round(ReadTrack(ToFloor,6));
  for Stage := Low(TTiming) to High(TTiming) do
    Result.Timing[Stage] := ReadTrack(Timing[Stage],TRACK_TIMING[Stage].Initial);
  Result.Hall := Hall.Value <> 0;
  for Landing := Low(TLandingStage) to High(TLandingStage) do
  begin
    VariantValue := HallItems[Kind,Landing].Value;
    Result.HallVariants[Landing] := hvFirst;
    if InRange(VariantValue,Ord(Low(THallVariant)),Ord(High(THallVariant))) then
      Result.HallVariants[Landing] := THallVariant(VariantValue);
  end;
  Result.EyeHeight := ReadTrack(EyeHeight,DefaultEyeHeight);
  Result.WalkingBob := ReadTrack(Bob,DefaultWalkingBob);
  Result.GazeX := ReadTrack(GazeX,ElevatorFX_Settings.DefaultGazeX);
  Result.GazeY := ReadTrack(GazeY,ElevatorFX_Settings.DefaultGazeY);
  Result.GazePeriod := ReadTrack(GazePeriod,ElevatorFX_Settings.DefaultGazePeriod);
  Result.SoundVolume := ReadTrack(Volume,DefaultSoundVolume);
end;

end.
