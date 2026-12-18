/// low-level access to the HarfBuzz library, for text shaping and font subsetting
// - this unit is a part of the Open Source Synopse mORMot framework 2,
// licensed under a MPL/GPL/LGPL three license - see LICENSE.md
unit mormot.lib.harfbuzz;

{
  *****************************************************************************

   HarfBuzz Text Shaping and Font Subsetting for POSIX
   - HarfBuzz Minimal API Bindings (dynamic loading)
   - IFontShaper Implementation, using the mormot.lib.freetype face
   - hb-subset Minimal API Bindings (dynamic loading)
   - IFontSubsetter Implementation, retaining the glyph IDs

   The initialization section registers FontShaper when libharfbuzz.so.0 /
   libharfbuzz.0.dylib loads, and FontSubsetter when libharfbuzz-subset and
   libharfbuzz (HarfBuzz 2.9+) load: each library is optional.

  *****************************************************************************
}

interface

{$I ..\mormot.defines.inc}

{$ifdef OSWINDOWS}

// do-nothing-unit on Windows system

implementation

{$else}

uses
  sysutils,
  mormot.core.base,
  mormot.core.os,
  mormot.lib.core,
  mormot.lib.freetype;


{ ****************** HarfBuzz Minimal API Bindings }

/// load the HarfBuzz shared library dynamically; returns false if not found
function LoadHarfBuzz: boolean;


{ ****************** hb-subset Minimal API Bindings }

const
  /// hb_subset_flags_t values from harfbuzz/hb-subset.h (HarfBuzz 10.2.0)
  HB_SUBSET_FLAGS_NO_HINTING     = $00000001;
  HB_SUBSET_FLAGS_RETAIN_GIDS    = $00000002;
  HB_SUBSET_FLAGS_NOTDEF_OUTLINE = $00000040;

var
  /// flags passed to hb_subset_input_set_flags()
  // - RETAIN_GIDS is mandatory: the PDF engine writes the original glyph IDs
  // - NOTDEF_OUTLINE keeps the .notdef box, so a missing glyph stays visible
  // - NO_HINTING drops the TrueType bytecode, which PDF viewers hardly use
  HbSubsetFlags: cardinal = HB_SUBSET_FLAGS_RETAIN_GIDS or
    HB_SUBSET_FLAGS_NOTDEF_OUTLINE or HB_SUBSET_FLAGS_NO_HINTING;
  /// drop the GSUB/GPOS/GDEF tables from the subset
  // - a PDF viewer never shapes text, and the glyph set of the request already
  // holds every shaped glyph that was drawn
  HbSubsetDropLayoutTables: boolean = true;

/// load libharfbuzz-subset and libharfbuzz dynamically
// - returns false if a library or one of the required symbols is missing,
// e.g. with a HarfBuzz older than 2.9 which lacks hb_subset_or_fail()
function LoadHarfBuzzSubset: boolean;


implementation


{ ****************** HarfBuzz Minimal API Bindings }

type
  hb_font_t      = pointer;
  hb_buffer_t    = pointer;
  hb_direction_t = integer;
  hb_codepoint_t = cardinal;
  hb_position_t  = integer;
  hb_mask_t      = cardinal;

  /// HarfBuzz glyph info record (matches hb_glyph_info_t in harfbuzz/hb.h)
  hb_glyph_info_t = packed record
    codepoint: hb_codepoint_t; // shaped glyph ID (not a Unicode codepoint)
    mask: hb_mask_t;
    cluster: cardinal; // index of corresponding source character
    var1_: cardinal;   // HarfBuzz-internal
    var2_: cardinal;   // HarfBuzz-internal
  end;
  // array pointer for indexed access to hb_buffer_get_glyph_infos result
  hb_glyph_info_array     = array[0..high(integer) div SizeOf(hb_glyph_info_t) - 1]
                              of hb_glyph_info_t;
  Phb_glyph_info_array    = ^hb_glyph_info_array;

  /// HarfBuzz glyph position record (matches hb_glyph_position_t in harfbuzz/hb.h)
  hb_glyph_position_t = packed record
    x_advance: hb_position_t; // horizontal advance in font units
    y_advance: hb_position_t;
    x_offset: hb_position_t;
    y_offset: hb_position_t;
    var_: integer; // HarfBuzz-internal
  end;
  // array pointer for indexed access to hb_buffer_get_glyph_positions result
  hb_glyph_position_array  = array[0..high(integer) div SizeOf(hb_glyph_position_t) - 1]
                               of hb_glyph_position_t;
  Phb_glyph_position_array = ^hb_glyph_position_array;

const
  /// hb_direction_t values from harfbuzz/hb-common.h
  HB_DIRECTION_LTR = 4;
  HB_DIRECTION_RTL = 5;

  /// hb_script_t values from harfbuzz/hb-common.h: the ISO 15924 tags of the
  // scripts which take the script of the text around them
  HB_SCRIPT_COMMON = $5A797979;    // 'Zyyy'
  HB_SCRIPT_INHERITED = $5A696E68; // 'Zinh'
  HB_SCRIPT_UNKNOWN = $5A7A7A7A;   // 'Zzzz'

  /// FT_LOAD_NO_HINTING keeps the advances free of grid-fitting distortion
  // - do NOT use FT_LOAD_NO_SCALE here: HarfBuzz dropped its "return raw design
  //   units" behaviour for that flag, and now always multiplies the advance by
  //   a factor derived from the font scale, which yields 0 for every glyph
  HB_FT_LOAD_NO_HINTING = 2; // = FT_LOAD_NO_HINTING = 1 shl 1

// HarfBuzz function pointer types (cdecl, all from libharfbuzz)
type
  Thb_ft_font_create = function(
    face: FT_Face; destroy_: pointer): hb_font_t; cdecl;
  Thb_ft_font_set_load_flags = procedure(
    font: hb_font_t; load_flags: integer); cdecl;
  Thb_font_destroy = procedure(
    font: hb_font_t); cdecl;
  Thb_buffer_create = function: hb_buffer_t; cdecl;
  Thb_buffer_destroy = procedure(
    buffer: hb_buffer_t); cdecl;
  Thb_buffer_add_utf16 = procedure(
    buffer: hb_buffer_t; text: PWideChar; text_length: integer;
    item_offset: cardinal; item_length: integer); cdecl;
  Thb_buffer_set_direction = procedure(
    buffer: hb_buffer_t; direction: hb_direction_t); cdecl;
  Thb_buffer_guess_segment_properties = procedure(
    buffer: hb_buffer_t); cdecl;
  Thb_buffer_set_script = procedure(
    buffer: hb_buffer_t; script: cardinal); cdecl;
  Thb_unicode_funcs_get_default = function: pointer; cdecl;
  Thb_unicode_script = function(
    ufuncs: pointer; unicode: cardinal): cardinal; cdecl;
  Thb_script_get_horizontal_direction = function(
    script: cardinal): hb_direction_t; cdecl;
  Thb_shape = procedure(
    font: hb_font_t; buffer: hb_buffer_t;
    features: pointer; num_features: cardinal); cdecl;
  Thb_buffer_get_glyph_infos = function(
    buffer: hb_buffer_t; out length: cardinal): Phb_glyph_info_array; cdecl;
  Thb_buffer_get_glyph_positions = function(
    buffer: hb_buffer_t; out length: cardinal): Phb_glyph_position_array; cdecl;

  /// the loaded libharfbuzz and the function pointers of the shaper
  // - the function fields are resolved in their declaration order
  THarfBuzzLib = class(TSynLibrary)
  protected
    fLoaded: boolean;
  public
    ft_font_create: Thb_ft_font_create;
    font_destroy: Thb_font_destroy;
    buffer_create: Thb_buffer_create;
    buffer_destroy: Thb_buffer_destroy;
    buffer_add_utf16: Thb_buffer_add_utf16;
    buffer_set_direction: Thb_buffer_set_direction;
    buffer_guess_segment_properties: Thb_buffer_guess_segment_properties;
    shape: Thb_shape;
    buffer_get_glyph_infos: Thb_buffer_get_glyph_infos;
    buffer_get_glyph_positions: Thb_buffer_get_glyph_positions;
    // the script runs of a mixed text - all available since HarfBuzz 0.9.2
    buffer_set_script: Thb_buffer_set_script;
    unicode_funcs_get_default: Thb_unicode_funcs_get_default;
    unicode_script: Thb_unicode_script;
    script_get_horizontal_direction: Thb_script_get_horizontal_direction;
    // optional - available since HarfBuzz 0.9.5; used to set FT_LOAD_NO_HINTING
    ft_font_set_load_flags: Thb_ft_font_set_load_flags;
    /// true once the library is loaded - false on nil
    function Loaded: boolean;
      {$ifdef HASINLINE} inline; {$endif}
  end;

const
  /// the libharfbuzz names for the shaper, tried in this order
  HARFBUZZ_LIB_NAMES: array[0 .. {$ifdef OSDARWIN} 5 {$else} 1 {$endif}] of TFileName = (
    {$ifdef OSDARWIN}
    'libharfbuzz.0.dylib',
    'libharfbuzz.dylib',
    '/opt/homebrew/lib/libharfbuzz.0.dylib',
    '/opt/homebrew/lib/libharfbuzz.dylib',
    '/usr/local/lib/libharfbuzz.0.dylib',
    '/usr/local/lib/libharfbuzz.dylib');
    {$else}
    'libharfbuzz.so.0',
    'libharfbuzz.so');
    {$endif OSDARWIN}

  /// the entries of THarfBuzzLib, in the order of its fields
  HARFBUZZ_ENTRIES: array[0 .. 15] of PAnsiChar = (
    'ft_font_create',
    'font_destroy',
    'buffer_create',
    'buffer_destroy',
    'buffer_add_utf16',
    'buffer_set_direction',
    'buffer_guess_segment_properties',
    'shape',
    'buffer_get_glyph_infos',
    'buffer_get_glyph_positions',
    'buffer_set_script',
    'unicode_funcs_get_default',
    'unicode_script',
    'script_get_horizontal_direction',
    '?ft_font_set_load_flags',
    nil);

var
  HarfBuzz: THarfBuzzLib;

function THarfBuzzLib.Loaded: boolean;
begin
  result := (self <> nil) and
            fLoaded;
end;

function LoadHarfBuzz: boolean;
var
  lib: THarfBuzzLib;
  err: string;
begin
  result := HarfBuzz.Loaded;
  if result then
    exit;
  lib := THarfBuzzLib.Create;
  if lib.TryLoadLibrary(HARFBUZZ_LIB_NAMES) and
     lib.ResolveAll(@HARFBUZZ_ENTRIES, @@lib.ft_font_create, 'hb_', nil, @err) then
  begin
    lib.fLoaded := true;
    HarfBuzz := lib;
    result := true;
  end
  else
    lib.Free; // the next call tries again
end;


{ ****************** IFontShaper Implementation }

function From26Dot6(AValue: hb_position_t): integer;
  {$ifdef HASINLINE} inline; {$endif}
begin // round half away from zero, the sign being kept for the offsets
  if AValue >= 0 then
    result := (AValue + 32) shr 6
  else
    result := -((32 - AValue) shr 6);
end;

// true if the text holds a character of a script that needs OpenType shaping:
// what Uniscribe's ScriptItemize marks as complex, so that a Latin text is
// left to the caller unshaped on both platforms
function NeedsShaping(Text: PWideChar; Len: integer): boolean;
var
  i: integer;
  c: cardinal;
begin
  result := true;
  for i := 0 to Len - 1 do
  begin
    c := ord(Text[i]);
    if ((c >= $0590) and (c <= $109F)) or // Hebrew, Arabic, Indic ... Myanmar
       ((c >= $1780) and (c <= $18AF)) or // Khmer, Mongolian
       ((c >= $A800) and (c <= $ABFF)) or // Syloti Nagri ... Meetei Mayek
       ((c >= $FB1D) and (c <= $FDFF)) or // Hebrew and Arabic presentation forms A
       ((c >= $FE70) and (c <= $FEFE)) then // Arabic presentation forms B
      exit;
  end;
  result := false;
end;

type
  /// HarfBuzz implementation of IFontShaper and IFontRunShaper
  // - returns false for a text which is not RightToLeft and has no character
  // of a script that needs shaping (NeedsShaping)
  // - otherwise one run per script run, each shaped with the whole text as
  // context, its direction from its script, and a number in right to left
  // text a left to right run of its own; in visual order by bidi levels: the
  // base direction is RTL if RightToLeft is set, LTR otherwise, as
  // Uniscribe's ScriptItemize sees it - no full bidi (no FriBidi)
  // - a run with glyph 0 is fskShaped + fsoMissingGlyphs; Analysis holds its
  // hb_script_t, for ShapeRun
  THarfBuzzShaper = class(TInterfacedObject, IFontShaper, IFontRunShaper)
  public
    function Shape(Text: PWideChar; Len: integer; Font: TFontHandle;
      RightToLeft: boolean; out Runs: TFontShapedRuns): boolean;
    function ShapeRun(Text: PWideChar; Len: integer; Font: TFontHandle;
      var Run: TFontShapedRun): boolean;
  end;

// the HarfBuzz font of a face sized to 1000 units per em, nil on failure
function HbFont(Font: TFontHandle): hb_font_t;
var
  ctx: PFreeTypeFont;
begin
  result := nil;
  ctx := PFreeTypeFont(Font);
  if (ctx = nil) or
     (ctx^.Face = nil) or
     // hb_ft_font_create() copies the scale out of ft_face^.size^.metrics, so
     // the face must be sized first or every advance comes back as 0
     not FreeTypeSetEmSize1000(ctx) then
    exit;
  result := HarfBuzz.ft_font_create(ctx^.Face, nil);
  if (result <> nil) and
     Assigned(HarfBuzz.ft_font_set_load_flags) then
    HarfBuzz.ft_font_set_load_flags(result, HB_FT_LOAD_NO_HINTING);
end;

// shape the part of Run in the whole text: Kind, Outcome and the glyph arrays
// set - new arrays; false if HarfBuzz gave nothing
function HbShapeRun(Font: hb_font_t; Text: PWideChar; Len: integer;
  var Run: TFontShapedRun): boolean;
var
  buf: hb_buffer_t;
  infos: Phb_glyph_info_array;
  positions: Phb_glyph_position_array;
  count: cardinal;
  i: integer;
  missing: boolean;
begin
  result := false;
  buf := HarfBuzz.buffer_create;
  try
    // the whole text as context: joining survives the edge of the part
    HarfBuzz.buffer_add_utf16(buf, Text, Len, Run.TextStart, Run.TextLen);
    if Run.Rtl then
      HarfBuzz.buffer_set_direction(buf, HB_DIRECTION_RTL)
    else
      HarfBuzz.buffer_set_direction(buf, HB_DIRECTION_LTR);
    if Run.Analysis <> 0 then
      HarfBuzz.buffer_set_script(buf, Run.Analysis);
    HarfBuzz.buffer_guess_segment_properties(buf); // the language
    HarfBuzz.shape(Font, buf, nil, 0);
    count := 0;
    infos := HarfBuzz.buffer_get_glyph_infos(buf, count);
    positions := HarfBuzz.buffer_get_glyph_positions(buf, count);
    if (count = 0) or
       (infos = nil) or
       (positions = nil) then
      exit;
    Run.Glyphs := nil; // new arrays: a copy of the run keeps the old ones
    Run.Advances := nil;
    Run.Offsets := nil;
    Run.YOffsets := nil;
    Run.Clusters := nil;
    SetLength(Run.Glyphs, count);
    SetLength(Run.Advances, count);
    SetLength(Run.Offsets, count);
    SetLength(Run.YOffsets, count);
    SetLength(Run.Clusters, count);
    missing := false;
    for i := 0 to integer(count) - 1 do
    begin
      Run.Glyphs[i] := word(infos[i].codepoint);
      if Run.Glyphs[i] = 0 then
        missing := true; // the font has no glyph for a character
      Run.Clusters[i] := integer(infos[i].cluster); // in the whole text
      // one em = 1000 units, so the 26.6 values are PDF units shifted by 6 bits
      Run.Advances[i] := From26Dot6(positions[i].x_advance);
      Run.Offsets[i] := From26Dot6(positions[i].x_offset);
      Run.YOffsets[i] := From26Dot6(positions[i].y_offset);
    end;
    Run.Kind := fskShaped;
    if missing then
      Run.Outcome := fsoMissingGlyphs
    else
      Run.Outcome := fsoDone;
    result := true;
  finally
    HarfBuzz.buffer_destroy(buf);
  end;
end;

const
  // the scripts of bidi class AL, after which a European digit is an Arabic
  // number (UAX #9 W2)
  HB_SCRIPT_ARABIC = $41726162;          // 'Arab'
  HB_SCRIPT_SYRIAC = $53797263;          // 'Syrc'
  HB_SCRIPT_THAANA = $54686161;          // 'Thaa'
  HB_SCRIPT_HANIFI_ROHINGYA = $526F6867; // 'Rohg'
  // the bidi class of a code unit of a number
  NUM_EN = 1;
  NUM_AN = 2;

// a European number terminator: percent, currency and degree signs (bidi
// class ET)
function HbIsTerminator(c: cardinal): boolean;
begin
  case c of
    ord('#'), ord('$'), ord('%'), $00A2..$00A5, $00B0, $00B1, $0609, $060A,
    $066A, $2030..$2034, $20A0..$20CF:
      result := true;
  else
    result := false;
  end;
end;

// the code units of numbers (UAX #9 W2, W4, W5): NUM_EN, NUM_AN or 0
procedure HbNumbers(Text: PWideChar; Len: integer;
  const Scripts: TCardinalDynArray; out Kind: TByteDynArray);
var
  i: integer;
  c, sc: cardinal;
  al: boolean;
begin
  SetLength(Kind, Len);
  al := false;
  for i := 0 to Len - 1 do
  begin
    c := ord(Text[i]);
    sc := Scripts[i];
    if ((c >= $0660) and (c <= $0669)) or
       (c = $066B) or
       (c = $066C) then
      Kind[i] := NUM_AN // Arabic-Indic digits, decimal and thousands separator
    else if ((c >= ord('0')) and (c <= ord('9'))) or
            ((c >= $06F0) and (c <= $06F9)) then
    begin
      if al then
        Kind[i] := NUM_AN
      else
        Kind[i] := NUM_EN;
    end
    else if (sc <> HB_SCRIPT_COMMON) and
            (sc <> HB_SCRIPT_INHERITED) and
            (sc <> HB_SCRIPT_UNKNOWN) then
      // the last strong character decides
      al := (sc = HB_SCRIPT_ARABIC) or
            (sc = HB_SCRIPT_SYRIAC) or
            (sc = HB_SCRIPT_THAANA) or
            (sc = HB_SCRIPT_HANIFI_ROHINGYA);
  end;
  // a single separator between two numbers of one class joins them: + and -
  // between European ones only
  for i := 1 to Len - 2 do
    if (Kind[i] = 0) and
       (Kind[i - 1] <> 0) and
       (Kind[i - 1] = Kind[i + 1]) then
      case ord(Text[i]) of
        ord('+'), ord('-'):
          if Kind[i - 1] = NUM_EN then
            Kind[i] := NUM_EN;
        ord('.'), ord(','), ord(':'), ord('/'), $00A0:
          Kind[i] := Kind[i - 1];
      end;
  // terminators next to a European number join it, on either side
  for i := 1 to Len - 1 do
    if (Kind[i] = 0) and
       (Kind[i - 1] = NUM_EN) and
       HbIsTerminator(ord(Text[i])) then
      Kind[i] := NUM_EN;
  for i := Len - 2 downto 0 do
    if (Kind[i] = 0) and
       (Kind[i + 1] = NUM_EN) and
       HbIsTerminator(ord(Text[i])) then
      Kind[i] := NUM_EN;
  // a mark after a number stays with it: a keycap, a variation selector
  for i := 1 to Len - 1 do
    if (Kind[i] = 0) and
       (Kind[i - 1] <> 0) and
       (Scripts[i] = HB_SCRIPT_INHERITED) then
      Kind[i] := Kind[i - 1];
end;

// the script runs of a text: Common, Inherited and Unknown take the script
// before them, at the start the first one after them (as ICU's ScriptRun);
// Levels: the bidi level of each run - a number in right to left text
// (HbNumbers) is a left to right run of its own, one level up (UAX #9 I2)
procedure HbScriptRuns(Text: PWideChar; Len: integer; BaseRtl: boolean;
  out Runs: TFontShapedRuns; out Levels: TByteDynArray);
var
  ufuncs: pointer;
  scripts: TCardinalDynArray;
  num: TByteDynArray;
  i, n, first: integer;
  c, sc, last: cardinal;
  d: hb_direction_t;
  rtl, isnum: boolean;
begin
  Runs := nil;
  Levels := nil;
  ufuncs := HarfBuzz.unicode_funcs_get_default;
  SetLength(scripts, Len);
  i := 0;
  while i < Len do
  begin
    c := ord(Text[i]);
    n := 1;
    if (c >= $D800) and
       (c <= $DBFF) and
       (i + 1 < Len) and
       (ord(Text[i + 1]) >= $DC00) and
       (ord(Text[i + 1]) <= $DFFF) then
    begin
      c := ((c - $D800) shl 10) + (cardinal(ord(Text[i + 1])) - $DC00) + $10000;
      n := 2;
    end;
    sc := HarfBuzz.unicode_script(ufuncs, c);
    scripts[i] := sc;
    if n = 2 then
      scripts[i + 1] := sc;
    inc(i, n);
  end;
  HbNumbers(Text, Len, scripts, num);
  // neutral code units take the script before them
  last := 0;
  first := -1;
  for i := 0 to Len - 1 do
    if (scripts[i] = HB_SCRIPT_COMMON) or
       (scripts[i] = HB_SCRIPT_INHERITED) or
       (scripts[i] = HB_SCRIPT_UNKNOWN) then
    begin
      if last <> 0 then
        scripts[i] := last;
    end
    else
    begin
      last := scripts[i];
      if first < 0 then
        first := i;
    end;
  // and those at the start the first script after them
  if first > 0 then
    for i := 0 to first - 1 do
      scripts[i] := scripts[first];
  // one run per script, and per number within right to left text
  n := 0;
  i := 0;
  while i < Len do
  begin
    SetLength(Runs, n + 1);
    SetLength(Levels, n + 1);
    Runs[n].TextStart := i;
    sc := scripts[i];
    if first < 0 then
      rtl := BaseRtl // no script at all: the base direction
    else
    begin
      d := HarfBuzz.script_get_horizontal_direction(sc);
      rtl := d = HB_DIRECTION_RTL; // INVALID or LTR: left to right
    end;
    isnum := rtl and (num[i] <> 0);
    while (i < Len) and
          (scripts[i] = sc) and
          (not rtl or ((num[i] <> 0) = isnum)) do
      inc(i);
    Runs[n].TextLen := i - Runs[n].TextStart;
    Runs[n].Analysis := sc;
    Runs[n].Rtl := rtl and not isnum;
    if isnum then
      Levels[n] := 2
    else if rtl then
      Levels[n] := 1
    else if BaseRtl then
      Levels[n] := 2
    else
      Levels[n] := 0;
    inc(n);
  end;
end;

// the visual order of the runs (UAX #9 L2): from the highest level down to
// 1, each sequence of runs at that level or above is reversed
procedure HbVisualOrder(var Runs: TFontShapedRuns; var Levels: TByteDynArray);
var
  i, j, lvl, top: integer;
  tmp: TFontShapedRun;
  b: byte;

  procedure Reverse(a, z: integer);
  begin
    while a < z do
    begin
      tmp := Runs[a];
      Runs[a] := Runs[z];
      Runs[z] := tmp;
      b := Levels[a];
      Levels[a] := Levels[z];
      Levels[z] := b;
      inc(a);
      dec(z);
    end;
  end;

begin
  top := 0;
  for i := 0 to high(Levels) do
    if Levels[i] > top then
      top := Levels[i];
  for lvl := top downto 1 do
  begin
    i := 0;
    while i <= high(Runs) do
      if Levels[i] >= lvl then
      begin
        j := i;
        while (j < high(Runs)) and
              (Levels[j + 1] >= lvl) do
          inc(j);
        Reverse(i, j);
        i := j + 1;
      end
      else
        inc(i);
  end;
end;

function THarfBuzzShaper.Shape(Text: PWideChar; Len: integer;
  Font: TFontHandle; RightToLeft: boolean; out Runs: TFontShapedRuns): boolean;
var
  font_: hb_font_t;
  levels: TByteDynArray;
  i: integer;
begin
  result := false;
  Runs := nil;
  if not HarfBuzz.Loaded or
     (Font = nil) or
     (Text = nil) or
     (Len <= 0) or
     not (RightToLeft or NeedsShaping(Text, Len)) then
    exit;
  font_ := HbFont(Font);
  if font_ = nil then
    exit;
  try
    HbScriptRuns(Text, Len, RightToLeft, Runs, levels);
    for i := 0 to high(Runs) do
      if not HbShapeRun(font_, Text, Len, Runs[i]) then
      begin
        Runs[i].Kind := fskPlain; // HarfBuzz gave nothing: drawn unshaped
        Runs[i].Outcome := fsoFailed;
      end;
    HbVisualOrder(Runs, levels);
    result := Runs <> nil;
  finally
    HarfBuzz.font_destroy(font_);
  end;
end;

function THarfBuzzShaper.ShapeRun(Text: PWideChar; Len: integer;
  Font: TFontHandle; var Run: TFontShapedRun): boolean;
var
  font_: hb_font_t;
  r: TFontShapedRun;
begin
  result := false;
  if not HarfBuzz.Loaded or
     (Text = nil) or
     (Run.TextStart < 0) or
     (Run.TextLen <= 0) or
     (Run.TextStart + Run.TextLen > Len) then
    exit;
  font_ := HbFont(Font);
  if font_ = nil then
    exit;
  try
    r := Run;
    if HbShapeRun(font_, Text, Len, r) then
    begin
      Run := r;
      result := true;
    end;
  finally
    HarfBuzz.font_destroy(font_);
  end;
end;


{ ****************** hb-subset Minimal API Bindings }

type
  hb_blob_t         = pointer;
  hb_face_t         = pointer;
  hb_set_t          = pointer;
  hb_subset_input_t = pointer;

const
  /// hb_memory_mode_t from harfbuzz/hb-blob.h
  HB_MEMORY_MODE_READONLY = 1;
  /// hb_subset_sets_t from harfbuzz/hb-subset.h
  HB_SUBSET_SETS_DROP_TABLE_TAG = 3;
  /// HB_TAG() values of the OpenType layout tables
  HB_TAG_GSUB = $47535542;
  HB_TAG_GPOS = $47504F53;
  HB_TAG_GDEF = $47444546;

// hb-subset function pointer types (cdecl)
type
  Thb_blob_create = function(data: PAnsiChar; length: cardinal;
    mode: integer; user_data, destroy_: pointer): hb_blob_t; cdecl;
  Thb_blob_destroy = procedure(blob: hb_blob_t); cdecl;
  Thb_blob_get_data = function(blob: hb_blob_t;
    out length: cardinal): PAnsiChar; cdecl;
  Thb_face_create = function(blob: hb_blob_t; index: cardinal): hb_face_t; cdecl;
  Thb_face_destroy = procedure(face: hb_face_t); cdecl;
  Thb_face_reference_blob = function(face: hb_face_t): hb_blob_t; cdecl;
  Thb_set_add = procedure(set_: hb_set_t; codepoint: cardinal); cdecl;
  Thb_subset_input_create_or_fail = function: hb_subset_input_t; cdecl;
  Thb_subset_input_destroy = procedure(input: hb_subset_input_t); cdecl;
  Thb_subset_input_get_set = function(input: hb_subset_input_t): hb_set_t; cdecl;
  Thb_subset_input_set = function(input: hb_subset_input_t;
    set_type: integer): hb_set_t; cdecl;
  Thb_subset_input_set_flags = procedure(input: hb_subset_input_t;
    value: cardinal); cdecl;
  Thb_subset_or_fail = function(source: hb_face_t;
    input: hb_subset_input_t): hb_face_t; cdecl;

  /// the libharfbuzz functions used by the subsetter
  // - the function fields are resolved in their declaration order
  // - loaded on its own: the subsetter does not depend on the shaper
  THarfBuzzSubsetCoreLib = class(TSynLibrary)
  public
    blob_create: Thb_blob_create;
    blob_destroy: Thb_blob_destroy;
    blob_get_data: Thb_blob_get_data;
    face_create: Thb_face_create;
    face_destroy: Thb_face_destroy;
    face_reference_blob: Thb_face_reference_blob;
    set_add: Thb_set_add;
  end;

  /// the loaded libharfbuzz-subset and its function pointers
  // - hb_blob_*, hb_face_* and hb_set_* live in libharfbuzz, not in
  // libharfbuzz-subset, so both libraries are opened: Core holds the first
  THarfBuzzSubsetLib = class(TSynLibrary)
  protected
    fLoaded: boolean;
    fCore: THarfBuzzSubsetCoreLib;
  public
    input_create_or_fail: Thb_subset_input_create_or_fail;
    input_destroy: Thb_subset_input_destroy;
    input_unicode_set: Thb_subset_input_get_set;
    input_glyph_set: Thb_subset_input_get_set;
    input_set: Thb_subset_input_set;
    input_set_flags: Thb_subset_input_set_flags;
    subset_or_fail: Thb_subset_or_fail;
    destructor Destroy; override;
    /// true once both libraries are loaded - false on nil
    function Loaded: boolean;
      {$ifdef HASINLINE} inline; {$endif}
    /// the libharfbuzz part
    property Core: THarfBuzzSubsetCoreLib
      read fCore;
  end;

const
  /// the libharfbuzz names for the subsetter, tried in this order
  HBSUBSET_CORE_LIB_NAMES: array[0 .. {$ifdef OSDARWIN} 2 {$else} 1 {$endif}] of TFileName = (
    {$ifdef OSDARWIN}
    'libharfbuzz.0.dylib',
    '/opt/homebrew/lib/libharfbuzz.0.dylib',
    '/usr/local/lib/libharfbuzz.0.dylib');
    {$else}
    'libharfbuzz.so.0',
    'libharfbuzz.so');
    {$endif OSDARWIN}

  /// the libharfbuzz-subset names, tried in this order
  HBSUBSET_LIB_NAMES: array[0 .. {$ifdef OSDARWIN} 2 {$else} 1 {$endif}] of TFileName = (
    {$ifdef OSDARWIN}
    'libharfbuzz-subset.0.dylib',
    '/opt/homebrew/lib/libharfbuzz-subset.0.dylib',
    '/usr/local/lib/libharfbuzz-subset.0.dylib');
    {$else}
    'libharfbuzz-subset.so.0',
    'libharfbuzz-subset.so');
    {$endif OSDARWIN}

  /// the entries of THarfBuzzSubsetCoreLib, in the order of its fields
  HBSUBSET_CORE_ENTRIES: array[0 .. 7] of PAnsiChar = (
    'blob_create',
    'blob_destroy',
    'blob_get_data',
    'face_create',
    'face_destroy',
    'face_reference_blob',
    'set_add',
    nil);

  /// the entries of THarfBuzzSubsetLib, in the order of its fields
  // - no partial mode: HarfBuzz < 2.9 has only the deprecated subset API
  HBSUBSET_ENTRIES: array[0 .. 7] of PAnsiChar = (
    'input_create_or_fail',
    'input_destroy',
    'input_unicode_set',
    'input_glyph_set',
    'input_set',
    'input_set_flags',
    'or_fail',
    nil);

var
  HbSubset: THarfBuzzSubsetLib;

destructor THarfBuzzSubsetLib.Destroy;
begin
  fCore.Free;
  inherited Destroy;
end;

function THarfBuzzSubsetLib.Loaded: boolean;
begin
  result := (self <> nil) and
            fLoaded;
end;

procedure UnloadHarfBuzzSubset;
begin
  FreeAndNil(HbSubset); // calls FreeLib on both libraries
end;

function LoadHarfBuzzSubset: boolean;
var
  lib: THarfBuzzSubsetLib;
  err: string;
begin
  result := HbSubset.Loaded;
  if result then
    exit;
  lib := THarfBuzzSubsetLib.Create;
  lib.fCore := THarfBuzzSubsetCoreLib.Create;
  if lib.fCore.TryLoadLibrary(HBSUBSET_CORE_LIB_NAMES) and
     lib.TryLoadLibrary(HBSUBSET_LIB_NAMES) and
     lib.fCore.ResolveAll(@HBSUBSET_CORE_ENTRIES, @@lib.fCore.blob_create,
       'hb_', nil, @err) and
     lib.ResolveAll(@HBSUBSET_ENTRIES, @@lib.input_create_or_fail,
       'hb_subset_', nil, @err) then
  begin
    lib.fLoaded := true;
    HbSubset := lib;
    result := true;
  end
  else
    lib.Free; // the next call tries again
end;


{ ****************** IFontSubsetter Implementation }

type
  /// hb-subset implementation of IFontSubsetter
  // - Font is not used: the caller hands a face already extracted from a .ttc
  THarfBuzzSubsetter = class(TInterfacedObject, IFontSubsetter)
  public
    function Subset(const Face: RawByteString; const Request: TFontSubsetRequest;
      Font: TFontHandle; out Output: RawByteString): boolean;
    /// false: the request holds WinAnsi code points, while a symbol font maps
    // its glyphs at U+F0xx - hb-subset would drop them
    function SupportsSymbolic: boolean;
  end;

function THarfBuzzSubsetter.SupportsSymbolic: boolean;
begin
  result := false;
end;

// both outline flavours are embeddable: glyf goes to /FontFile2, CFF to
// /FontFile3 with /Subtype /OpenType - the caller tells them apart by the
// sfnt signature of the subset, which hb-subset preserves
function IsEmbeddableOutlines(const AFace: RawByteString): boolean;
begin
  result := (length(AFace) > 12) and
            ((copy(AFace, 1, 4) = #0#1#0#0) or
             (copy(AFace, 1, 4) = 'true') or
             (copy(AFace, 1, 4) = 'OTTO'));
end;

function THarfBuzzSubsetter.Subset(const Face: RawByteString;
  const Request: TFontSubsetRequest; Font: TFontHandle;
  out Output: RawByteString): boolean;
var
  blob, subblob: hb_blob_t;
  face_, subface: hb_face_t;
  input: hb_subset_input_t;
  s: hb_set_t;
  data: PAnsiChar;
  len: cardinal;
  i: PtrInt;
  lib: THarfBuzzSubsetLib;
  core: THarfBuzzSubsetCoreLib;
begin
  result := false;
  Output := '';
  if not HbSubset.Loaded or
     not IsEmbeddableOutlines(Face) then
    exit;
  lib := HbSubset;
  core := HbSubset.Core;
  // READONLY: Face outlives the blob, which is destroyed below
  blob := core.blob_create(pointer(Face), length(Face), HB_MEMORY_MODE_READONLY,
    nil, nil);
  face_ := core.face_create(blob, 0); // a .ttc face was already extracted
  input := lib.input_create_or_fail;
  subface := nil;
  try
    if input = nil then
      exit;
    s := lib.input_unicode_set(input);
    for i := 0 to high(Request.Unicodes) do
      core.set_add(s, Request.Unicodes[i]);
    s := lib.input_glyph_set(input);
    core.set_add(s, 0); // .notdef is always part of a TrueType font
    for i := 0 to high(Request.Glyphs) do
      core.set_add(s, Request.Glyphs[i]);
    lib.input_set_flags(input, HbSubsetFlags or HB_SUBSET_FLAGS_RETAIN_GIDS);
    if HbSubsetDropLayoutTables then
    begin
      s := lib.input_set(input, HB_SUBSET_SETS_DROP_TABLE_TAG);
      core.set_add(s, HB_TAG_GSUB);
      core.set_add(s, HB_TAG_GPOS);
      core.set_add(s, HB_TAG_GDEF);
    end;
    subface := lib.subset_or_fail(face_, input);
    if subface = nil then
      exit;
    subblob := core.face_reference_blob(subface);
    try
      len := 0;
      data := core.blob_get_data(subblob, len);
      // HarfBuzz < 10.0 returns an sfnt without tables instead of nil for a
      // face without glyphs: no table means failure, so the face goes whole
      if (data = nil) or
         (len < 12) or
         (((ord(data[4]) shl 8) or ord(data[5])) = 0) then
        exit;
      FastSetRawByteString(Output, data, len);
      result := true;
    finally
      core.blob_destroy(subblob);
    end;
  finally
    if subface <> nil then
      core.face_destroy(subface);
    if input <> nil then
      lib.input_destroy(input);
    core.face_destroy(face_);
    core.blob_destroy(blob);
  end;
end;


var
  // what this unit registered, so that only its own services are released
  RegisteredShaper: IFontShaper;
  RegisteredSubsetter: IFontSubsetter;

procedure RegisterHarfBuzz;
begin
  if LoadHarfBuzz then
  begin
    RegisteredShaper := THarfBuzzShaper.Create;
    FontShaper := RegisteredShaper;
  end;
  if LoadHarfBuzzSubset then
  begin
    RegisteredSubsetter := THarfBuzzSubsetter.Create;
    FontSubsetter := RegisteredSubsetter;
  end;
end;

procedure UnregisterHarfBuzz;
begin
  // release the services before the libraries they call
  if FontShaper = RegisteredShaper then
    FontShaper := nil;
  if FontSubsetter = RegisteredSubsetter then
    FontSubsetter := nil;
  RegisteredShaper := nil;
  RegisteredSubsetter := nil;
  FreeAndNil(HarfBuzz); // calls FreeLib
  UnloadHarfBuzzSubset;
end;


initialization
  RegisterHarfBuzz;

finalization
  UnregisterHarfBuzz;

{$endif OSWINDOWS}

end.
