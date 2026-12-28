program castle_renderer;

{$mode objfpc}{$H+}

{
  Castle renderer - a small Castle Game Engine console application.

  It loads a 3D model, sets the camera position and direction,
  renders a single frame, saves it to an image file, and exits.

  Usage:
    castle-renderer -m <model-file> -o <image-file>
                    [-cp <x>,<y>,<z>]  camera position (up axis is +Y)
                    [-cd <x>,<y>,<z>]  camera direction
                    [-cl <x>,<y>,<z>]  look-at point, alternative to -cd
                                       (only one of -cl / -cd at a time)
                    [-bc <#rrggbb>]    background color (default #333333)
                    [-unlit]           render the model unlit (flat colors)
                    [-outline]         render a black outline (silhouette)
                    [-res <W>x<H>]     image size (default 1024x768)
                    [-p [view]]        4-view preview sheet (front/right/top/iso),
                                       or a single auto-framed view (view =
                                       front, back, left, right, top, bottom);
                                       ignores -cp/-cd/-cl, camera auto-frames
                                       the whole scene
                    [-ortho]           orthogonal (non-perspective) camera

  Supported model formats: everything Castle Game Engine supports
  (.x3d, .x3dv, .wrl, .wrz, .glb, .gltf, .obj, .stl, .dae, .3ds, ...).
}

uses
  SysUtils, Classes, StrUtils, Math,
  CastleVectors, CastleBoxes, CastleColors, CastleRenderOptions, CastleLog,
  CastleWindow, CastleTransform, CastleScene, CastleViewport,
  CastleProjection, CastleImages;

{ Studio lighting: a three-point directional setup (warm key light,
  cool soft fill light, bright rim/back light) plus a weak bounce light
  from below, so the underside of the model is not left pitch black. }
procedure AddStudioLights(const Scene: TCastleScene);

  procedure AddLight(const ADirection: TVector3; const AColor: TVector3;
    const AIntensity: Single);
  var
    Light: TCastleDirectionalLight;
  begin
    Light := TCastleDirectionalLight.Create(nil);
    Light.Direction := ADirection;
    Light.Color := AColor;
    Light.Intensity := AIntensity;
    Scene.Add(Light);
  end;

begin
  { Key light: strong, warm, from upper-front-left of the subject. }
  AddLight(Vector3(0.5, 0.6, 0.62), Vector3(1.0, 0.96, 0.9), 1.3);
  { Fill light: weaker, cool, from the other side, lifting the shadows. }
  AddLight(Vector3(-0.6, 0.15, 0.5), Vector3(0.85, 0.92, 1.0), 0.45);
  { Rim / back light: from behind, separates the subject from the background. }
  AddLight(Vector3(0.1, 0.35, -0.93), Vector3(1.0, 1.0, 1.0), 0.9);
  { Bottom bounce light: weak, cool, from below (like light bouncing off a
    studio floor), lifts the underside that the three top lights miss. }
  AddLight(Vector3(0.15, -0.9, 0.25), Vector3(0.8, 0.85, 0.95), 0.45);
end;

procedure PrintUsage(const ExeName: String);
begin
  Writeln('Castle renderer - render a 3D model to an image file.');
  Writeln;
  Writeln('Usage:');
  Writeln('  ', ExeName, ' -m <model-file> -o <image-file>');
  Writeln('             [-cp <x>,<y>,<z>]  camera position (up axis is +Y)');
  Writeln('             [-cd <x>,<y>,<z>]  camera direction');
  Writeln('             [-cl <x>,<y>,<z>]  look-at point, alternative to -cd');
  Writeln('                                (only one of -cl / -cd at a time)');
  Writeln('             [-bc <#rrggbb>]    background color (default #333333)');
  Writeln('             [-unlit]           render the model unlit (flat colors)');
  Writeln('             [-outline]         render a black outline (silhouette)');
  Writeln('             [-res <W>x<H>]     image size (default 1024x768)');
  Writeln('             [-p [view]]        4-view preview sheet (front/right/');
  Writeln('                                top/iso), or a single auto-framed view');
  Writeln('                                when a view name is given (front, back,');
  Writeln('                                left, right, top, bottom); ignores');
  Writeln('                                -cp/-cd, auto-frames the whole scene');
  Writeln('             [-ortho]           orthogonal (non-perspective) camera');
  Writeln;
  Writeln('If -cp / -cd are omitted, the camera is placed automatically');
  Writeln('so that the whole model is visible.');
end;

{ Parse a hex color: "#rrggbb", "rrggbb", or with alpha "rrggbbaa". }
function ParseHexColor(const S: String; out V: TVector4): Boolean;

  function HexDigit(const C: Char): Integer;
  var
    U: Char;
  begin
    U := UpperCase(C)[1];
    if U in ['0' .. '9'] then Result := Ord(U) - 48
    else if U in ['A' .. 'F'] then Result := Ord(U) - 55
    else Result := -1;
  end;

  function HexByte(const Hi, Lo: Char): Integer;
  begin
    if (HexDigit(Hi) < 0) or (HexDigit(Lo) < 0) then Result := -1
    else Result := HexDigit(Hi) * 16 + HexDigit(Lo);
  end;

var
  H: String;
  R, G, B, A: Integer;
begin
  Result := false;
  H := S;
  if (Length(H) > 0) and (H[1] = '#') then Delete(H, 1, 1);
  if not (Length(H) in [6, 8]) then Exit;
  R := HexByte(H[1], H[2]);
  G := HexByte(H[3], H[4]);
  B := HexByte(H[5], H[6]);
  if (R < 0) or (G < 0) or (B < 0) then Exit;
  if Length(H) = 8 then
  begin
    A := HexByte(H[7], H[8]);
    if A < 0 then Exit;
  end
  else A := 255;
  V := Vector4(R / 255, G / 255, B / 255, A / 255);
  Result := true;
end;

const
  { 3x5 pixel font (row-major), used only for the preview sheet labels. }
  PreviewFont: array [0 .. 5] of record Ch: Char; Mask: string[15] end = (
    (Ch: 'F'; Mask: '111100110100100'),
    (Ch: 'R'; Mask: '110101110101101'),
    (Ch: 'T'; Mask: '111010010010010'),
    (Ch: 'I'; Mask: '111010010010111'),
    (Ch: 'S'; Mask: '011100010001110'),
    (Ch: 'O'; Mask: '111101101101111'));

function PreviewFontMask(const C: Char): String;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to High(PreviewFont) do
    if PreviewFont[I].Ch = C then Exit(PreviewFont[I].Mask);
end;

{ Draw a small pixel-font label at (X, Y) of the given image, in the given color. }
procedure DrawPreviewLabel(const Sheet: TRGBImage; const Text: String;
  const X, Y: Integer; const Color: TVector4);
var
  I, CX, CY, SX, SY: Integer;
  Mask: String;
begin
  for I := 1 to Length(Text) do
  begin
    Mask := PreviewFontMask(Text[I]);
    if Mask = '' then Continue;
    { Image rows are bottom-up, but mask row 0 is the glyph top: it must be
      written to the highest row (4 - CY), otherwise labels come out flipped. }
    for CY := 0 to 4 do
      for CX := 0 to 2 do
        if Mask[(4 - CY) * 3 + CX + 1] = '1' then
          for SY := 0 to 1 do
            for SX := 0 to 1 do
              Sheet.Colors[X + (I - 1) * 8 + CX * 2 + SX,
                Y + CY * 2 + SY, 0] := Color;
  end;
end;

{ Copy all pixels of Src into Dst at (DstX, DstY). }
procedure BlitImage(const Dst: TRGBImage; const Src: TRGBImage;
  const DstX, DstY: Integer);
var
  Row: Integer;
  SrcPtr, DstPtr: Pointer;
  RowBytes: Cardinal;
begin
  RowBytes := Src.Width * 3;
  for Row := 0 to Integer(Src.Height) - 1 do
  begin
    SrcPtr := Pointer(PtrUInt(Src.RawPixels) + PtrUInt(Row) * PtrUInt(RowBytes));
    DstPtr := Pointer(PtrUInt(Dst.RawPixels) +
      PtrUInt(Integer(DstY) + Row) * PtrUInt(Dst.Width) * 3 +
      PtrUInt(DstX) * 3);
    Move(SrcPtr^, DstPtr^, RowBytes);
  end;
end;

{ Size the clipping planes to the actual camera-to-model distances.
  CGE's automatic near plane is a fixed 0.06 regardless of scene scale, which
  clips small models (a gem a few cm across) whose auto-framed camera sits
  closer than that. Set planes explicitly from the bounding-box distances. }
procedure SetClipPlanes(const Camera: TCastleCamera; const Eye: TVector3;
  const BBox: TBox3D);
var
  MinD, MaxD: Single;
begin
  BBox.PointDistances(Eye, MinD, MaxD);
  if MinD < 1e-4 then MinD := 1e-4;
  Camera.ProjectionNear := MinD * 0.5;
  Camera.ProjectionFar := MaxD * 2 + 1;
end;

{ Place the camera along EyeOffset from the bounding-box center, at a distance
  that fits the whole bounding box into the view (45-degree FOV, 15% margin). }
procedure FitCameraToBox(const Camera: TCastleCamera;
  const EyeOffset, Up: TVector3; const BBox: TBox3D);
var
  C, Eye, Dir: TVector3;
  R, Dist: Single;
begin
  C := BBox.Center;
  R := (BBox.Max - BBox.Min).Length * 0.5;
  if R < 0.001 then R := 1.0;
  Dist := R / Tan(Pi / 8) * 1.15;
  Dir := EyeOffset / EyeOffset.Length;
  Eye := C + Dir * Dist;
  Camera.Translation := Eye;
  Camera.Up := Up;
  Camera.Direction := (C - Eye) / (C - Eye).Length;
  SetClipPlanes(Camera, Eye, BBox);
end;

{ After the camera direction is set, size the orthographic projection to fit
  the scene bounding box (15% margin), respecting the viewport aspect ratio. }
procedure FitOrthoToBox(const Camera: TCastleCamera; const Aspect: Single;
  const BBox: TBox3D);
var
  Fwd, Up, R: TVector3;
  Corners: array [0 .. 7] of TVector3;
  I: Integer;
  P: TVector3;
  MinR, MaxR, MinU, MaxU, ER, EU: Single;
  W, H: Single;
begin
  Fwd := Camera.Direction;
  Up := Camera.Up;
  R := TVector3.CrossProduct(Fwd, Up);
  Corners[0] := Vector3(BBox.Min.X, BBox.Min.Y, BBox.Min.Z);
  Corners[1] := Vector3(BBox.Max.X, BBox.Min.Y, BBox.Min.Z);
  Corners[2] := Vector3(BBox.Min.X, BBox.Max.Y, BBox.Min.Z);
  Corners[3] := Vector3(BBox.Max.X, BBox.Max.Y, BBox.Min.Z);
  Corners[4] := Vector3(BBox.Min.X, BBox.Min.Y, BBox.Max.Z);
  Corners[5] := Vector3(BBox.Max.X, BBox.Min.Y, BBox.Max.Z);
  Corners[6] := Vector3(BBox.Min.X, BBox.Max.Y, BBox.Max.Z);
  Corners[7] := Vector3(BBox.Max.X, BBox.Max.Y, BBox.Max.Z);
  MinR := 1e30; MaxR := -1e30; MinU := 1e30; MaxU := -1e30;
  for I := 0 to 7 do
  begin
    P := Corners[I];
    ER := P.X * R.X + P.Y * R.Y + P.Z * R.Z;
    EU := P.X * Up.X + P.Y * Up.Y + P.Z * Up.Z;
    if ER < MinR then MinR := ER;
    if ER > MaxR then MaxR := ER;
    if EU < MinU then MinU := EU;
    if EU > MaxU then MaxU := EU;
  end;
  ER := (MaxR - MinR) * 1.15;
  EU := (MaxU - MinU) * 1.15;
  if ER < 0.001 then ER := 1.0;
  if EU < 0.001 then EU := 1.0;
  { Expand the other dimension so the frustum follows the viewport aspect
    without cropping: the limiting dimension keeps its fitted extent. }
  if (ER / EU) > Aspect then
  begin
    W := ER;
    H := W / Aspect;
  end
  else
  begin
    H := EU;
    W := H * Aspect;
  end;
  Camera.Orthographic.Width := W;
  Camera.Orthographic.Height := H;
  { With Origin (0,0) the camera position anchors the LEFT-BOTTOM corner of
    the orthographic window; (0.5, 0.5) centers it on the camera axis, which
    looks at the scene center. }
  Camera.Orthographic.Origin := Vector2(0.5, 0.5);
end;

{ Draw the lines separating the views of the preview sheet.
  The line color is the negative of the background color. }
procedure DrawPreviewSeparators(const Sheet: TRGBImage; const S: Integer;
  const LineColor: TVector4);
var
  X, Y: Integer;
begin
  for X := S - 1 to S do
    for Y := 0 to Integer(Sheet.Height) - 1 do
      Sheet.Colors[X, Y, 0] := LineColor;
  for Y := S - 1 to S do
    for X := 0 to Integer(Sheet.Width) - 1 do
      Sheet.Colors[X, Y, 0] := LineColor;
end;

{ Render the 4-view preview sheet: front / right / top / isometric, each view
  auto-framing the whole scene, composited into one 2x2 image. }
procedure RenderPreviewQuad(const Window: TCastleWindow;
  const Viewport: TCastleViewport; const BBox: TBox3D;
  const S: Integer; const BgColor: TVector4; const OutputFile: String;
  const Ortho: Boolean);
var
  Dirs: array [0 .. 3] of TVector3;
  Ups: array [0 .. 3] of TVector3;
  Imgs: array [0 .. 3] of TRGBImage;
  Sheet: TRGBImage;
  LineColor: TVector4;
  I: Integer;
begin
  { Model space is Y-up. Front = the +Z side. }
  Dirs[0] := Vector3(0, 0, 1);    Ups[0] := Vector3(0, 1, 0);  { front }
  Dirs[1] := Vector3(1, 0, 0);    Ups[1] := Vector3(0, 1, 0);  { right }
  Dirs[2] := Vector3(0, 1, 0);    Ups[2] := Vector3(0, 0, -1); { top }
  Dirs[3] := Vector3(0.55, 0.45, 0.7); Ups[3] := Vector3(0, 1, 0); { isometric }

  for I := 0 to 3 do
  begin
    FitCameraToBox(Viewport.Camera, Dirs[I], Ups[I], BBox);
    if Ortho then
      FitOrthoToBox(Viewport.Camera, 1.0, BBox);
    Imgs[I] := Window.Container.SaveScreen;
  end;

  { Note: image pixel rows of CGE images are bottom-up, hence the
    Y coordinates of the labels below are measured from the bottom. }
  Sheet := TRGBImage.Create(S * 2, S * 2);
  try
    BlitImage(Sheet, Imgs[0], 0, S);   { front: top-left }
    BlitImage(Sheet, Imgs[1], S, S);   { right: top-right }
    BlitImage(Sheet, Imgs[2], 0, 0);   { top: bottom-left }
    BlitImage(Sheet, Imgs[3], S, 0);   { isometric: bottom-right }
    { Lines separating the views: negative of the background color. }
    LineColor := Vector4(1 - BgColor.X, 1 - BgColor.Y, 1 - BgColor.Z, 1);
    DrawPreviewSeparators(Sheet, S, LineColor);
    DrawPreviewLabel(Sheet, 'F', 8, 2 * S - 8 - 10, LineColor);
    DrawPreviewLabel(Sheet, 'R', S + 8, 2 * S - 8 - 10, LineColor);
    DrawPreviewLabel(Sheet, 'T', 8, S - 8 - 10, LineColor);
    DrawPreviewLabel(Sheet, 'ISO', S + 8, S - 8 - 10, LineColor);
    SaveImage(Sheet, OutputFile);
  finally
    Sheet.Free;
    for I := 0 to 3 do Imgs[I].Free;
  end;
end;

{ True if S names one of the single preview views. }
function IsValidPreviewFace(const S: String): Boolean;
begin
  Result := (S = 'front') or (S = 'back') or (S = 'left') or
    (S = 'right') or (S = 'top') or (S = 'bottom');
end;

{ Camera eye-offset direction and up vector for a single preview view.
  Model space is Y-up; front is the +Z side. }
function PreviewFaceDir(const S: String; out Dir, Up: TVector3): Boolean;
begin
  Result := true;
  if SameText(S, 'front') then
  begin Dir := Vector3(0, 0, 1); Up := Vector3(0, 1, 0); end
  else if SameText(S, 'back') then
  begin Dir := Vector3(0, 0, -1); Up := Vector3(0, 1, 0); end
  else if SameText(S, 'right') then
  begin Dir := Vector3(1, 0, 0); Up := Vector3(0, 1, 0); end
  else if SameText(S, 'left') then
  begin Dir := Vector3(-1, 0, 0); Up := Vector3(0, 1, 0); end
  else if SameText(S, 'top') then
  begin Dir := Vector3(0, 1, 0); Up := Vector3(0, 0, -1); end
  else if SameText(S, 'bottom') then
  begin Dir := Vector3(0, -1, 0); Up := Vector3(0, 0, 1); end
  else
    Result := false;
end;

procedure PrintUsageAndExit(const Msg: String; const ExitCode: Integer);
begin
  Writeln(Msg);
  Writeln;
  PrintUsage(ExtractFileName(ParamStr(0)));
  Halt(ExitCode);
end;

{ Parse "x,y,z" (commas, spaces or semicolons as separators) into TVector3. }
function ParseVector(const S: String; out V: TVector3): Boolean;
var
  Parts: TStringArray;
  I, N: Integer;
  F: Single;
  SS: String;
begin
  Result := false;
  SS := StringReplace(S, ',', ' ', [rfReplaceAll]);
  SS := StringReplace(SS, ';', ' ', [rfReplaceAll]);
  Parts := SplitString(SS, ' ');
  N := 0;
  for I := 0 to High(Parts) do
  begin
    if (Parts[I] <> '') and (N < 3) then
    begin
      if not TryStrToFloat(Parts[I], F) then Exit;
      case N of
        0: V.X := F;
        1: V.Y := F;
        2: V.Z := F;
      end;
      Inc(N);
    end;
  end;
  Result := N = 3;
end;

{ Parse "WxH" resolution string. }
function ParseResolution(const S: String; out W, H: Cardinal): Boolean;
var
  Parts: TStringArray;
  TW, TH: Integer;
  SS: String;
begin
  Result := false;
  SS := StringReplace(S, 'X', 'x', [rfReplaceAll]);
  Parts := SplitString(SS, 'x');
  if Length(Parts) <> 2 then Exit;
  if not TryStrToInt(Parts[0], TW) or not TryStrToInt(Parts[1], TH) then Exit;
  if (TW <= 0) or (TH <= 0) then Exit;
  W := TW;
  H := TH;
  Result := true;
end;

var
  I: Integer;
  ModelFile, OutputFile: String;
  CamPos, CamDir, CamLook, LookDir: TVector3;
  HasCamPos, HasCamDir, HasCamLook: Boolean;
  ImgWidth, ImgHeight: Cardinal;
  PanelSize: Integer;
  Preview: Boolean;
  PreviewFace: String;
  FaceDir, FaceUp: TVector3;
  BgColor: TVector4;
  Unlit: Boolean;
  Outline: Boolean;
  Ortho: Boolean;
  Debug: Boolean;
  Window: TCastleWindow;
  Scene: TCastleScene;
  Viewport: TCastleViewport;
  BBox: TBox3D;
  Center, Eye: TVector3;
  Dist: Single;
begin
  ModelFile := '';
  OutputFile := '';
  CamPos := Vector3(0, 0, 0);
  CamDir := Vector3(0, 0, -1);
  HasCamPos := false;
  HasCamDir := false;
  HasCamLook := false;
  PreviewFace := '';
  ImgWidth := 1024;
  ImgHeight := 768;
  BgColor := Vector4(0.2, 0.2, 0.2, 1);

  I := 1;
  while I <= ParamCount do
  begin
    if SameText(ParamStr(I), '-m') or SameText(ParamStr(I), '--model') then
    begin
      Inc(I);
      if I > ParamCount then
        PrintUsageAndExit(ExtractFileName(ParamStr(0)) +
          ': missing value for parameter', 2);
      ModelFile := ParamStr(I);
    end
    else if SameText(ParamStr(I), '-o') or SameText(ParamStr(I), '--output') then
    begin
      Inc(I);
      if I > ParamCount then
        PrintUsageAndExit(ExtractFileName(ParamStr(0)) +
          ': missing value for parameter', 2);
      OutputFile := ParamStr(I);
    end
    else if SameText(ParamStr(I), '-cp') or SameText(ParamStr(I), '--camera-position') then
    begin
      Inc(I);
      if I > ParamCount then
        PrintUsageAndExit(ExtractFileName(ParamStr(0)) +
          ': missing value for parameter', 2);
      if not ParseVector(ParamStr(I), CamPos) then
        PrintUsageAndExit(ExtractFileName(ParamStr(0)) + ': bad camera position "' +
          ParamStr(I) + '" (expected x,y,z)', 2);
      HasCamPos := true;
    end
    else if SameText(ParamStr(I), '-cd') or SameText(ParamStr(I), '--camera-direction') then
    begin
      Inc(I);
      if I > ParamCount then
        PrintUsageAndExit(ExtractFileName(ParamStr(0)) +
          ': missing value for parameter', 2);
      if not ParseVector(ParamStr(I), CamDir) then
        PrintUsageAndExit(ExtractFileName(ParamStr(0)) + ': bad camera direction "' +
          ParamStr(I) + '" (expected x,y,z)', 2);
      HasCamDir := true;
    end
    else if SameText(ParamStr(I), '-cl') or SameText(ParamStr(I), '--look-at') then
    begin
      Inc(I);
      if I > ParamCount then
        PrintUsageAndExit(ExtractFileName(ParamStr(0)) +
          ': missing value for parameter', 2);
      if not ParseVector(ParamStr(I), CamLook) then
        PrintUsageAndExit(ExtractFileName(ParamStr(0)) + ': bad look-at point "' +
          ParamStr(I) + '" (expected x,y,z)', 2);
      HasCamLook := true;
    end
    else if SameText(ParamStr(I), '-bc') or SameText(ParamStr(I), '--background-color') then
    begin
      Inc(I);
      if I > ParamCount then
        PrintUsageAndExit(ExtractFileName(ParamStr(0)) +
          ': missing value for parameter', 2);
      if not ParseHexColor(ParamStr(I), BgColor) then
        PrintUsageAndExit(ExtractFileName(ParamStr(0)) + ': bad background color "' +
          ParamStr(I) + '" (expected #rrggbb or #rrggbbaa)', 2);
    end
    else if SameText(ParamStr(I), '-res') or SameText(ParamStr(I), '--resolution') then
    begin
      Inc(I);
      if I > ParamCount then
        PrintUsageAndExit(ExtractFileName(ParamStr(0)) +
          ': missing value for parameter', 2);
      if not ParseResolution(ParamStr(I), ImgWidth, ImgHeight) then
        PrintUsageAndExit(ExtractFileName(ParamStr(0)) + ': bad resolution "' +
          ParamStr(I) + '" (expected WxH)', 2);
    end
    else if SameText(ParamStr(I), '-unlit') or SameText(ParamStr(I), '--unlit') then
      Unlit := true
    else if SameText(ParamStr(I), '-outline') or SameText(ParamStr(I), '--outline') then
      Outline := true
    else if SameText(ParamStr(I), '-ortho') or SameText(ParamStr(I), '--orthographic') then
      Ortho := true
    else if SameText(ParamStr(I), '-p') or SameText(ParamStr(I), '--preview') then
    begin
      Preview := true;
      { Optional view name right after the flag: "-p front". }
      if (I < ParamCount) and (Length(ParamStr(I + 1)) > 0) and
         (ParamStr(I + 1)[1] <> '-') then
      begin
        PreviewFace := LowerCase(ParamStr(I + 1));
        Inc(I);
      end;
    end
    else if SameText(ParamStr(I), '-debug') or SameText(ParamStr(I), '--debug') then
      Debug := true
    else if SameText(ParamStr(I), '-h') or SameText(ParamStr(I), '--help') then
    begin
      PrintUsage(ExtractFileName(ParamStr(0)));
      Halt(0);
    end
    else
      PrintUsageAndExit(ExtractFileName(ParamStr(0)) + ': unknown parameter "' +
        ParamStr(I) + '"', 2);
    Inc(I);
  end;

  if (ModelFile = '') or not FileExists(ModelFile) then
    PrintUsageAndExit(ExtractFileName(ParamStr(0)) + ': missing or nonexistent model "' +
      ModelFile + '"', 2);
  if OutputFile = '' then
    PrintUsageAndExit(ExtractFileName(ParamStr(0)) + ': missing output image (-o)', 2);
  if Preview and (HasCamPos or HasCamDir or HasCamLook) then
    Writeln('Note: -p preview mode ignores -cp / -cd / -cl.');
  if HasCamLook and HasCamDir then
    PrintUsageAndExit(ExtractFileName(ParamStr(0)) +
      ': both -cl and -cd given; use only one of them', 2);
  if (PreviewFace <> '') and not IsValidPreviewFace(PreviewFace) then
    PrintUsageAndExit(ExtractFileName(ParamStr(0)) + ': bad preview view "' +
      PreviewFace + '" (expected front, back, left, right, top or bottom)', 2);

  Window := TCastleWindow.Create(nil);
  try
    Window.Caption := 'Castle renderer';
    if Preview and (PreviewFace = '') then
    begin
      { Each preview panel is a square; the sheet is 2x2 panels. }
      PanelSize := Min(Integer(ImgWidth), Integer(ImgHeight));
      Window.Width := PanelSize;
      Window.Height := PanelSize;
    end
    else
    begin
      Window.Width := ImgWidth;
      Window.Height := ImgHeight;
    end;
    Window.Open;
    try
      Scene := TCastleScene.Create(nil);
      try
        Writeln('Loading model: ', ModelFile);
        Scene.Load(ModelFile);
        BBox := Scene.BoundingBox;
        AddStudioLights(Scene);

        if Unlit then
          Scene.RenderOptions.Lighting := false;
        if Outline then
        begin
          Scene.RenderOptions.WireframeEffect := weSilhouette;
          Scene.RenderOptions.WireframeColor := BlackRGB;
          Scene.RenderOptions.LineWidth := 2;
        end;

        Viewport := TCastleViewport.Create(nil);
        try
          { Fill the whole window, dark studio background. }
          Viewport.FullSize := true;
          Viewport.BackgroundColor := BgColor;
          Viewport.Items.Add(Scene);
          Window.Controls.InsertFront(Viewport);

          if Ortho then
            Viewport.Camera.ProjectionType := ptOrthographic;

          if Preview and (PreviewFace = '') then
          begin
            { 4-view preview sheet; -cp / -cd are ignored. }
            RenderPreviewQuad(Window, Viewport, BBox, PanelSize, BgColor,
              OutputFile, Ortho);
          end
          else if Preview then
          begin
            { Single auto-framed view of the requested face. }
            PreviewFaceDir(PreviewFace, FaceDir, FaceUp);
            FitCameraToBox(Viewport.Camera, FaceDir, FaceUp, BBox);
            if Ortho then
              FitOrthoToBox(Viewport.Camera, ImgWidth / ImgHeight, BBox);
            Window.Container.SaveScreen(OutputFile);
          end
          else
          begin
            { Set the camera. The viewport owns its camera. }
            if HasCamLook then
            begin
              { -cl: aim at the given point; when -cp is absent the camera is
                placed in front of the model automatically. }
              if not HasCamPos then
              begin
                Center := BBox.Center;
                Dist := (BBox.Max - BBox.Min).Length * 0.5 * 3.0 + 1.0;
                Eye := Center + Vector3(0, 0, -Dist);
                CamPos := Eye;
              end;
              LookDir := CamLook - CamPos;
              if LookDir.Length < 0.000001 then
                PrintUsageAndExit(ExtractFileName(ParamStr(0)) +
                  ': -cl look-at point equals the camera position', 2);
              CamDir := LookDir / LookDir.Length;
            end
            else if not (HasCamPos and HasCamDir) then
            begin
              { No camera given: auto-frame the model. }
              Center := BBox.Center;
              Dist := (BBox.Max - BBox.Min).Length * 0.5 * 3.0 + 1.0;
              Eye := Center + Vector3(0, 0, -Dist);
              CamPos := Eye;
              CamDir := (Center - Eye) / (Center - Eye).Length;
            end;
            Viewport.Camera.Translation := CamPos;
            Viewport.Camera.Direction := CamDir;
            SetClipPlanes(Viewport.Camera, CamPos, BBox);
            if Ortho then
              FitOrthoToBox(Viewport.Camera, ImgWidth / ImgHeight, BBox);

            { Render a single frame and save it. }
            if Debug then
            begin
              Writeln('DEBUG container size: ', Window.Container.Width, 'x', Window.Container.Height);
              Writeln('DEBUG viewport render rect: ',
                Viewport.RenderRect.Left, ',', Viewport.RenderRect.Bottom,
                ' ', Viewport.RenderRect.Width, 'x', Viewport.RenderRect.Height);
              Writeln('DEBUG camera pos: ', Viewport.Camera.Translation.X, ' ',
                Viewport.Camera.Translation.Y, ' ', Viewport.Camera.Translation.Z);
              Writeln('DEBUG camera dir: ', Viewport.Camera.Direction.X, ' ',
                Viewport.Camera.Direction.Y, ' ', Viewport.Camera.Direction.Z);
              Writeln('DEBUG scene bbox: ', BBox.Min.X, ' ', BBox.Min.Y, ' ', BBox.Min.Z,
                ' .. ', BBox.Max.X, ' ', BBox.Max.Y, ' ', BBox.Max.Z);
            end;
            Window.Container.SaveScreen(OutputFile);
          end;
          Writeln('Saved render to: ', OutputFile);
        finally
          Viewport.Free;
        end;
      finally
        Scene.Free;
      end;
    finally
      Window.Close;
    end;
  finally
    Window.Free;
  end;
end.