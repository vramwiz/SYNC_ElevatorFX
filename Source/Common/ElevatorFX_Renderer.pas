unit ElevatorFX_Renderer;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 立ち絵モードは StandFan と同じ DrawPoly の座標系を使う。一人称は内蔵カメラで描く。

{$POINTERMATH ON}

interface

uses AviUtl2FilterTypes, ElevatorFX_Settings, ElevatorFX_Timeline,
  ElevatorFX_Model, ElevatorFX_Mesh, ElevatorFX_Raster;

type
  TDrawFace = record
    Vertices: TFaceVertices;
    Depth: Single;
    Sequence: Integer;
  end;

  TElevatorRenderer = class
  private
    FModel: TElevatorModel;
    FPov: TPovRaster;
    FFaces: TArray<TDrawFace>;
    FStream: TArray<TVertexColorNorm>;
    FCount: Integer;
    procedure Queue(const Vertices: TFaceVertices; Depth: Single);
    procedure SortFaces;
    procedure DrawPov(const Settings: TFxSettings; const Pose: TFramePose);
    procedure DrawSprite(Video: PFILTER_PROC_VIDEO; const Settings: TFxSettings; const Pose: TFramePose;
      HasCameraAPI: Boolean);
    function Submit(Video: PFILTER_PROC_VIDEO; Count: Integer): Boolean;
  public
    constructor Create;
    destructor Destroy; override;
    // Video は今回の描画中だけ借用する。標準画像を描く場合は1、DrawPolyで完結する場合は0。
    function Draw(Video: PFILTER_PROC_VIDEO; const Settings: TFxSettings; Clock: Double;
      HasCameraAPI: Boolean): Byte;
  end;

implementation

uses
  System.Math, System.Generics.Collections, System.Generics.Defaults;

const
  WhitePixel: TPIXEL_RGBA = (R:255; G:255; B:255; A:255);
  CameraTarget = 4;
  DrawBatch = 12288;

type
  PVertex = ^TVertexColorNorm;

constructor TElevatorRenderer.Create;
begin
  inherited;
  FModel := TElevatorModel.Create;
  FPov := TPovRaster.Create;
end;

destructor TElevatorRenderer.Destroy;
begin
  FPov.Free;
  FModel.Free;
  inherited;
end;

procedure TElevatorRenderer.Queue(const Vertices: TFaceVertices; Depth: Single);
begin
  if FCount >= Length(FFaces) then SetLength(FFaces,Max(256,Length(FFaces)*2));
  FFaces[FCount].Vertices := Vertices;
  FFaces[FCount].Depth := Depth;
  FFaces[FCount].Sequence := FCount;
  Inc(FCount);
end;

procedure TElevatorRenderer.SortFaces;
begin
  if FCount <= 1 then Exit;
  TArray.Sort<TDrawFace>(FFaces,TComparer<TDrawFace>.Construct(
    function(const Left, Right: TDrawFace): Integer
    begin
      if Left.Depth > Right.Depth then Exit(-1);
      if Left.Depth < Right.Depth then Exit(1);
      Result := Left.Sequence-Right.Sequence;
    end),0,FCount);
end;

procedure TElevatorRenderer.DrawPov(const Settings: TFxSettings; const Pose: TFramePose);
var
  Part: TScenePart;
  Mesh: TMeshBuilder;
  Source: PVertex;
  Vertices: TFaceVertices;
  I,J: Integer;
  OffsetY: Single;
begin
  FCount := 0;
  for Part := Low(TScenePart) to High(TScenePart) do
  begin
    if not ShowPart(Part,Settings,Pose) then Continue;
    Mesh := FModel.Part(Part);
    if Mesh.Count = 0 then Continue;
    OffsetY := PartY(Part,Pose);
    Source := @Mesh.Vertices[0];
    for I := 1 to Mesh.Count div 3 do
    begin
      Move(Source^,Vertices,SizeOf(Vertices));
      for J := 0 to 2 do Vertices[J].Y := Vertices[J].Y+OffsetY;
      if Vertices[0].A >= 1 then FPov.Draw(Vertices)
      else Queue(Vertices,FPov.DepthOf(Vertices[0].X+Vertices[1].X+Vertices[2].X,
        Vertices[0].Y+Vertices[1].Y+Vertices[2].Y,Vertices[0].Z+Vertices[1].Z+Vertices[2].Z));
      Inc(Source,3);
    end;
  end;
  SortFaces;
  for I := 0 to FCount-1 do FPov.Draw(FFaces[I].Vertices);
end;

function TElevatorRenderer.Submit(Video: PFILTER_PROC_VIDEO; Count: Integer): Boolean;
var
  Offset, Batch: Integer;
begin
  Offset := 0;
  while Offset < Count do
  begin
    Batch := Min(DrawBatch,Count-Offset);
    if not Video^.DrawPoly(VERTEX_TRIANGLE_COLOR_NORM,@FStream[Offset],Batch,nil) then Exit(False);
    Inc(Offset,Batch);
  end;
  Result := True;
end;

function DepthAxis(const Output: TOBJECT_IMAGE_PARAM): TVec3;
var
  SX,CX,SY,CY: Double;
begin
  SinCos(DegToRad(Output.RX),SX,CX);
  SinCos(DegToRad(Output.RY),SY,CY);
  Result := Vec(-SY*Output.SX,SX*CY*Output.SY,CX*CY*Output.SZ);
end;

procedure TElevatorRenderer.DrawSprite(Video: PFILTER_PROC_VIDEO; const Settings: TFxSettings;
  const Pose: TFramePose; HasCameraAPI: Boolean);
var
  Part: TScenePart;
  Mesh: TMeshBuilder;
  Output: TOBJECT_IMAGE_PARAM;
  Axis: TVec3;
  Source: PVertex;
  Vertices: TFaceVertices;
  CameraDepth, HasOutput: Boolean;
  I,J,Used: Integer;
  OffsetY, OriginalX, OriginalNX: Single;
  RotSin, RotCos: Double;
begin
  if not Assigned(Video^.DrawPoly) then Exit;
  Video^.SetImageData(@WhitePixel,1,1);
  if Assigned(Video^.SetDefaultAnchor) then
    Video^.SetDefaultAnchor(0,0);

  Output := Default(TOBJECT_IMAGE_PARAM);
  HasOutput := Assigned(Video^.GetOutputImageParam) and
    Video^.GetOutputImageParam(nil,0,@Output,SizeOf(Output));
  if HasOutput and (Output.Alpha <= 0) then Exit;
  CameraDepth := (Video^.Object_^.Flag and CameraTarget) <> 0;
  if HasCameraAPI and Assigned(Video^.GetCameraMode) then CameraDepth := Video^.GetCameraMode() <> 0;
  CameraDepth := CameraDepth and (not HasOutput or (Output.Alpha >= 1));
  Axis := Vec(0,0,1);
  if HasOutput then Axis := DepthAxis(Output);

  SinCos(Pose.Yaw,RotSin,RotCos);
  Used := 0;
  FCount := 0;
  for Part := Low(TScenePart) to High(TScenePart) do
  begin
    if not ShowPart(Part,Settings,Pose) then Continue;
    Mesh := FModel.Part(Part);
    if Mesh.Count = 0 then Continue;
    OffsetY := PartY(Part,Pose);
    Source := @Mesh.Vertices[0];
    for I := 1 to Mesh.Count div 3 do
    begin
      Move(Source^,Vertices,SizeOf(Vertices));
      for J := 0 to 2 do
        with Vertices[J] do
        begin
          OriginalX := X;
          X := RotCos*X+RotSin*Z;
          Z := (RotCos*Z-RotSin*OriginalX)*Pose.ProjectionDepth+Pose.SceneShift;
          Y := Y+OffsetY;
          OriginalNX := NX;
          NX := RotCos*NX+RotSin*NZ;
          NZ := RotCos*NZ-RotSin*OriginalNX;
        end;
      if CameraDepth and (Vertices[0].A >= 1) then
      begin
        if Length(FStream) < Used+3 then SetLength(FStream,Max(768,Length(FStream)*2));
        Move(Vertices,FStream[Used],SizeOf(Vertices));
        Inc(Used,3);
      end
      else
        Queue(Vertices,Dot(Axis,Vec(Vertices[0].X+Vertices[1].X+Vertices[2].X,
          Vertices[0].Y+Vertices[1].Y+Vertices[2].Y,Vertices[0].Z+Vertices[1].Z+Vertices[2].Z)));
      Inc(Source,3);
    end;
  end;

  try
    if Assigned(Video^.SetCullingState) then Video^.SetCullingState(True);
    if Assigned(Video^.SetMaterialShine) then Video^.SetMaterialShine(0);
    // 先に不透明面の深度を書き、ガラスを奥から合成する。
    if not Submit(Video,Used) then Exit;
    SortFaces;
    if Length(FStream) < FCount*3 then SetLength(FStream,FCount*3);
    for I := 0 to FCount-1 do Move(FFaces[I].Vertices,FStream[I*3],SizeOf(Vertices));
    Submit(Video,FCount*3);
  finally
    if Assigned(Video^.SetCullingState) then Video^.SetCullingState(False);
  end;
end;

function TElevatorRenderer.Draw(Video: PFILTER_PROC_VIDEO; const Settings: TFxSettings;
  Clock: Double; HasCameraAPI: Boolean): Byte;
var
  Width, Height: Integer;
  Schedule: TSchedule;
  Pose: TFramePose;
begin
  Result := 0;
  Schedule := MakeSchedule(Settings);
  Pose := EvaluatePose(Settings,Schedule,Clock);
  FModel.Update(Settings.Appearance,Schedule,Pose,Settings.HallVariants[Pose.Landing]);
  if Settings.Performance <> pfFirstPerson then
  begin
    DrawSprite(Video,Settings,Pose,HasCameraAPI);
    Exit;
  end;
  if Video^.Scene <> nil then
  begin
    Width := Video^.Scene^.Width;
    Height := Video^.Scene^.Height;
  end
  else
  begin
    Width := Video^.Object_^.Width;
    Height := Video^.Object_^.Height;
  end;
  if not FPov.BeginFrame(Width,Height,Pose,Settings.Hall) then Exit;
  DrawPov(Settings,Pose);
  Video^.SetImageData(FPov.Finish,Width,Height);
  Result := 1;
end;

end.
