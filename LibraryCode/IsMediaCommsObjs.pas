unit IsMediaCommsObjs;

interface

{$IFDEF FPC}
{$DEFINE UseVCLBITMAP}
{$MODE Delphi}
// {$I InnovaLibDefsLaz.inc}
{$H+}
{$ELSE}
{$IFNDEF FMXApplication}
{$DEFINE UseVCLBITMAP}
{$ENDIF}
{$ENDIF}
{$IFDEF DoNotUseVCLBITMAP}
{$UNDEF UseVCLBITMAP}
{$ENDIF}

uses
{$IFDEF UseVCLBITMAP}
{$IFDEF FPC}
  Graphics,
{$ELSE}
  Vcl.Graphics,
  Vcl.Imaging.jpeg,
{$ENDIF}
  ISImageHelpers,
{$ELSE}
  Fmx.Graphics,
{$ENDIF}
{$IFDEF NextGen}
  IsNextGenPickup,
{$ENDIF}
{$IFDEF FPC}
  IsLazTimeSpan,
{$ELSE}
  TimeSpan,
{$ENDIF}
  Classes, SysUtils, {UITypes,} // IsStrUtl,
  ISRemoteConnectionIndyTCPObjs;

Type

{$IFDEF UseVCLBITMAP}
  TInGraphicProc = Procedure(AGraphic: TGraphic) of Object;
{$ELSE}
  TInGraphicProc = Procedure(AGraphic: TBitMap) of Object;
{$ENDIF}

  EExceptionIsMedia = class(Exception)
  end;

  TVideoComsChannel = Class(TISIndyTCPFullDuplexClient)
  Private
    FLastRxOrAcknowledgeGraphic, FLastTx: TTimeSpan;
    FManager: TObject;
    FOutGoingGraphicsRequested, FOpenGraphicChannelToActiveRx: Boolean;
    FOnInComingGraphic: TInGraphicProc;
    FLastPayload: AnsiString;
    FVideoInRptCount: integer;
{$IFDEF UseVCLBITMAP}
    Class Function RecoverGraphic(AData: AnsiString): TGraphic;
{$ELSE}
    Class Function RecoverGraphic(AData: AnsiString): TBitMap;
{$ENDIF}
    Class procedure StringAsStrm(AData: AnsiString; AStm: TStream);
    Class function StreamAsString(AStrm: TStream): AnsiString;
    // From IsStrUtl
    function GetOutGoingGraphicsRequested: Boolean;
  Protected
    function DoFullDuplexIncomingAction(AData: AnsiString): Boolean; override;
    procedure SyncedIncomingGraph;
    procedure SyncedCheckCloseGraphicWithNil;
    // will send a nil graphic to the on incoming graphic routine
    procedure WasClosedForcfullyOrGracefully; Override;
    function Write(AData: RawByteString): integer; override;
  Public
    Constructor Create; override;
    Destructor Destroy; override;
    Function SetManager(AManager: TObject): Boolean;
    Procedure DropManager(AManager: TObject);
    Procedure CheckChannelGraphicStillOpen;
    Class Function PackGraphic(AGraphic: Pointer): AnsiString;
{$IFDEF UseVCLBITMAP}
    Class Function TestGraphic(AGraph: TGraphic): TGraphic;
    Function GraphicCopy(AExisting: TGraphic): TGraphic;
{$ELSE}
    Class Function TestGraphic(AGraph: TBitMap): TBitMap;
    Function GraphicCopy(AExisting: TBitMap): TBitMap;
{$ENDIF}
    Function OpenChannel: Boolean;
    Function CloseChannel: Boolean;
    Function ChannelActiveWithGraphic(AInLastSeconds: integer = 30): Boolean;
    Function CloseRemoteCircuit: Boolean;
    Property OnInComingGraphic: TInGraphicProc Read FOnInComingGraphic
      write FOnInComingGraphic;
    Property InComingGraphicsActive: Boolean read FOpenGraphicChannelToActiveRx;
    Property OutGoingGraphicsRequested: Boolean
      read GetOutGoingGraphicsRequested;
    Property LastRxOrAcknowledgeGraphic: TTimeSpan
      read FLastRxOrAcknowledgeGraphic;
  end;

  TMediaCommands = (OpenTraffic, CloseTraffic, AcceptFMXBitmap, CloseTxCircuit,
    NullMediaCmd);

Function DecodeMediaCommand(Out AData: AnsiString; ACommand: AnsiString)
  : TMediaCommands;

{$IFDEF NextGen}

Var
  MediaCommandArray: Array [OpenTraffic .. NullMediaCmd] of AnsiString;

Const
{$ELSE}
Const
  MediaCommandArray: Array [OpenTraffic .. NullMediaCmd] of AnsiString =
    ('#OpenTraffic!', '#CloseTraffic!', '#AcceptFMXBitmap!', '#CloseCircuit!',
    '#Null!');
{$ENDIF}
  ObjStmNullFlag = 55;
  ObjStmRegBitMapObj = 68;
  ObjStmMetaFileObj = 77;
  ObjStmIconObj = 96;
  ObjStmJPEGObj = 22;
  ObjStmGraphEnd = 11;

Var
  CBitmapDelayms: integer = 30000;
  cVideoInactiveTime: TTimeSpan;
  // Set in inititalize

implementation

uses
{$IFNDEF FPC}
  IsMobileCaptureDevices,
{$IFDEF UseVCLBITMAP}
  Vcl.Imaging.pngimage,
{$ENDIF}
{$ENDIF}
  IsIndyUtils, IsGblLogCheck;

Function DecodeMediaCommand(Out AData: AnsiString; ACommand: AnsiString)
  : TMediaCommands;
Var
  i: TMediaCommands;
Begin
  Result := NullMediaCmd;
  if ACommand <> '' then
  Begin
    i := OpenTraffic;
    while (i < NullMediaCmd) and (Result = NullMediaCmd) do
      if Pos(MediaCommandArray[i], ACommand) = 1 then
        Result := i
      else
        inc(i);
  End;

  if Result = NullMediaCmd then
    AData := ACommand
  else
    AData := Copy(ACommand, Length(MediaCommandArray[Result]) + 1,
      Length(ACommand));
End;

{ TVideoComsChannel }

function TVideoComsChannel.ChannelActiveWithGraphic(AInLastSeconds
  : integer): Boolean;
begin
  Result := FChnlStopWatch.Elapsed < FLastRxOrAcknowledgeGraphic.Add
    (TTimeSpan.FromSeconds(AInLastSeconds));
end;

procedure TVideoComsChannel.CheckChannelGraphicStillOpen;
begin
  if FOpenGraphicChannelToActiveRx then
  Begin
    If not ChannelActiveWithGraphic(360) then
    begin
      if GblLogAllChlOpenClose then
        ISIndyUtilsException(Self, '# Closing Graphic Channel ' + TextID);
      FOpenGraphicChannelToActiveRx := false;
    end;
  end
  else if ChannelActiveWithGraphic(360) then
  begin
    // if not FOpenGraphicChannelToActiveRx then
    if GblLogAllChlOpenClose then
      ISIndyUtilsException(Self, '#Open Graphic Channel ' + TextID);
    FOpenGraphicChannelToActiveRx := true;
  end;

end;

function TVideoComsChannel.CloseChannel: Boolean;
Var
  TimeStmp: TTimeRec;
begin
  FOutGoingGraphicsRequested := false;
  TimeStmp.SetValue(Now);
  Result := FullDuplexDispatchNoWait(MediaCommandArray[CloseTraffic] +
    TimeStmp.TransString, 1) = 1;
end;

function TVideoComsChannel.CloseRemoteCircuit: Boolean;
Var
  TimeStmp: TTimeRec;
begin
  TimeStmp.SetValue(Now);
  Result := FullDuplexDispatchNoWait(MediaCommandArray[CloseTxCircuit] +
    TimeStmp.TransString, 1) = 1;
end;

constructor TVideoComsChannel.Create;
begin
  inherited;
  FVideoInRptCount := -1;
end;

destructor TVideoComsChannel.Destroy;
begin
  try
    if Assigned(FOnInComingGraphic) then
      Try
        FOnInComingGraphic(Nil);
      Except
        on E: Exception do
          ISIndyUtilsException(Self, E,
            'Destroy - Assigned(FOnInComingGraphic)');
      End;
{$IFNDEF FPC}
    if FManager is TIsMediaCapture then
      TIsMediaCapture(FManager).DropVideoCommsChannel(Self);
{$ENDIF}
    inherited;
  Except
    on E: Exception do
      ISIndyUtilsException(Self, E, 'Destroy');
  End;
end;

function TVideoComsChannel.DoFullDuplexIncomingAction
  (AData: AnsiString): Boolean;
Var
  Duration: TTimeSpan;
  TstTmStmp: TTimeRec; // Temp until all senders suport TTimeRec;
  StageComplete: AnsiString;
{$IFDEF UseVCLBITMAP}
  BitMap: TGraphic;
  // Class Function RecoverGraphic(AData: AnsiString): TGraphic;
{$ELSE}
  BitMap: TBitMap;
  // Class Function RecoverGraphic(AData: AnsiString): TBitMap;
{$ENDIF}
begin
  Result := false;
  FLastFullDplxIncoming := FChnlStopWatch.Elapsed;
{$IFDEF Debug}
  if Length(AData) > 4 then
    if FVideoInRptCount > 0 then
      Dec(FVideoInRptCount)
    Else
    begin
      if FVideoInRptCount < 0 then
        ISIndyUtilsException(Self, '#First Video In ' + TextID)
      else
        ISIndyUtilsException(Self, '#Video In Count of 100 ' + TextID);
      FVideoInRptCount := 100;
    end;
{$ENDIF}
  StageComplete := 'Start';
  Try
    Result := true;
    case DecodeMediaCommand(FLastPayload, AData) of
      OpenTraffic:
        Begin
          FOutGoingGraphicsRequested := true;
          FLastRxOrAcknowledgeGraphic := FLastFullDplxIncoming;
          If not TestTimeStamp(AData, CBitmapDelayms) then
            LogTimeStampFail(AData, 'Fail Open Traffic Timer');
        End;
      CloseTraffic:
        Begin
          FOutGoingGraphicsRequested := false;
          // FOpenGraphicChannelToActiveRx := false;
          If not TestTimeStamp(AData, CBitmapDelayms) then
            LogTimeStampFail(AData, 'Fail Close Traffic Timer');
        End;
      AcceptFMXBitmap:
        begin
          StageComplete := 'Start AcceptFMXBitmap';
          FLastRxOrAcknowledgeGraphic := FLastFullDplxIncoming;
          If Assigned(FOnInComingGraphic) then
            if SynchronizeResults then
              SyncReturn(SyncedIncomingGraph)
            Else
              Try
                StageComplete := 'Start RecoverGraphic';
                BitMap := RecoverGraphic(FLastPayload);
                try
                  StageComplete := 'Start FOnInComingGraphic';
                  FOnInComingGraphic(BitMap);
                finally
                  FreeAndNil(BitMap);
                end;
              Except
                On E: Exception do
                  ISIndyUtilsException(Self, E,
                    'DoFullDuplexIncomingAction #AcceptFMXBitmap ' +
                    StageComplete)
              End;
          If TstTmStmp.FromTransString(AData) then
            // Temp until all senders suport TTimeRec;
            If not TstTmStmp.DelayOfLessThan(CBitmapDelayms) then
              LogTimeStampFail(AData, 'Fail Bitmap Timer >' +
                IntToStr(Trunc(CBitmapDelayms / 1000)) + 'Sec ::');
          FOpenGraphicChannelToActiveRx := true;
          StageComplete := 'Start FOutGoingGraphicsRequested';
          If FOutGoingGraphicsRequested then
            If not OpenChannel then // respond with open traffic
              ISIndyUtilsException(Self, 'Open Channel Fail on ' + TextID);
        end;
      CloseTxCircuit:
        Begin
          StageComplete := 'Start CloseTxCircuit';
          // If not TestTimeStamp(AData,CBitmapDelayms) then
          // LogTimeStampFail(AData, 'Fail Close Traffic Timer CloseTxCircuit');
          ApplicationFlagThreadMsg(Self, 'Close Traffic Command');
          Free;
        End;
      NullMediaCmd:
        if (AData = '') and FOutGoingGraphicsRequested then // Poll
          OpenChannel
        else
          Result := Inherited DoFullDuplexIncomingAction(AData);
    else
      ISIndyUtilsException(Self, '#No Decode DoFullDuplexIncomingAction::' +
        FLastPayload);
    end;

    Duration := FChnlStopWatch.Elapsed - FLastFullDplxIncoming;
    if Duration.TotalSeconds > 2.5 then
      ISIndyUtilsException(Self, '#DoFullDuplexIncomingAction Processing Time ='
        + Duration.ToString)

  Except
    On E: Exception do
      ISIndyUtilsException(Self, E, 'DoFullDuplexIncomingAction>>' +
        StageComplete);
  End;
end;

procedure TVideoComsChannel.DropManager(AManager: TObject);
begin
  if FManager = AManager then
  Begin
    FManager := nil;
    PermHold := false;
  End;
end;

{$IFDEF UseVCLBITMAP}

Function TVideoComsChannel.GraphicCopy(AExisting: TGraphic): TGraphic;
{$ELSE}

Function TVideoComsChannel.GraphicCopy(AExisting: TBitMap): TBitMap;
{$ENDIF}
Var
  Sz, Sz2: LongInt;
  Tst: AnsiString;

begin
  try
    Result := nil;
    if AExisting = nil then
      Exit;
{$IFDEF UseVCLBITMAP}
    if AExisting is TBitMap then
      Result := TBitMap.Create
    else if AExisting is TPngImage then
      Result := TPngImage.Create
    else if AExisting is TJPEGImage then
      Result := TJPEGImage.Create
    else if AExisting is TIcon then
      Result := TIcon.Create
    else if AExisting is TGraphic then
      Result := TGraphic.Create
{$ELSE}
    if AExisting is TBitMap then
      Result := TBitMap.Create
{$ENDIF}
    Else
      ISIndyUtilsException(Self, '#GraphicCopy No Match');
    if Result <> nil then
      Result.Assign(AExisting);
  Except
    On E: Exception do
    Begin
      ISIndyUtilsException(Self, E, '#GraphicCopy');
      FreeAndNil(Result);
    end;
  end;
end;

function TVideoComsChannel.GetOutGoingGraphicsRequested: Boolean;
Var
  Tst: TTimeSpan;
begin
  if FOutGoingGraphicsRequested then
  Begin
    Tst := FLastRxOrAcknowledgeGraphic + cVideoInactiveTime;
    if FChnlStopWatch.Elapsed > Tst then
      FOutGoingGraphicsRequested := false;
  End;
  Result := FOutGoingGraphicsRequested;
end;

function TVideoComsChannel.OpenChannel: Boolean;
Var
  TimeStmp: TTimeRec;
begin
  FOutGoingGraphicsRequested := true;
  FOpenGraphicChannelToActiveRx := true;
  TimeStmp.SetValue(Now);
  Result := FullDuplexDispatchNoWait(MediaCommandArray[OpenTraffic] +
    TimeStmp.TransString, 1) < 5;
  if GblLogPollActions then
    ISIndyUtilsException(Self, 'Open# Traffic on ' + TextID);
end;

class function TVideoComsChannel.PackGraphic(AGraphic: Pointer): AnsiString;
Var
  m, MStrm: TMemoryStream;
  GType: Word;
  GObject: TObject;
  Sz: FixedInt;
  TimeStmp: TTimeRec;
{$IFDEF UseVCLBITMAP}
  GraphicOut: TGraphic;
{$ELSE}
  GraphicOut: TBitMap;
{$ENDIF}
begin
  TimeStmp.SetValue(Now);
  GObject := AGraphic;
  GraphicOut := AGraphic;
  m := nil;
  MStrm := TMemoryStream.Create;
  Try
    Begin
      if GObject = nil then
        GType := ObjStmNullFlag
      else
{$IFNDEF UseVclBitmap}
        if GObject is TBitMap then
          GType := ObjStmRegBitMapObj
{$ELSE}
      if GraphicOut is TBitMap then
        GType := ObjStmRegBitMapObj
      else if GraphicOut is TMetaFile then
        GType := ObjStmMetaFileObj
      else if GraphicOut is TIcon then
        GType := ObjStmIconObj
      else if GraphicOut is TJPEGImage then
        GType := ObjStmJPEGObj
{$ENDIF}
      else
        raise EExceptionIsMedia.Create('Invalid Graphic to File');

      MStrm.Write(GType, SizeOf(GType));
      if GType <> ObjStmNullFlag then
        try
          m := TMemoryStream.Create;
          if GraphicOut <> nil then
          begin
            GraphicOut.SaveToStream(m);
            Sz := m.Size;
            MStrm.Write(Sz, SizeOf(Sz));
            if Sz > 0 then
              MStrm.CopyFrom(m, 0);
          end;
        finally
          m.Free;
        end { try }
      Else
      Begin
        Sz := 0;
        MStrm.Write(Sz, SizeOf(Sz));
      End;
      MStrm.Write(Sz, SizeOf(Sz));
      GType := ObjStmGraphEnd;
      MStrm.Write(GType, SizeOf(GType));
      Result := StreamAsString(MStrm);
    End;
  Finally
    MStrm.Free;
  End;
  Result := MediaCommandArray[AcceptFMXBitmap] + Result + MediaCommandArray
    [NullMediaCmd] + TimeStmp.TransString;
end;

{$IFDEF UseVCLBITMAP}

Class function TVideoComsChannel.RecoverGraphic(AData: AnsiString): TGraphic;
{$ELSE}

Class function TVideoComsChannel.RecoverGraphic(AData: AnsiString): TBitMap;
{$ENDIF}
Var
  Stm, m: TMemoryStream;
  GType: Word;
  Sz, Sz2: LongInt;
  Tst: AnsiString;

begin
  try
    Result := nil;
    Stm := TMemoryStream.Create;
    Try
      StringAsStrm(AData, Stm);
      Stm.seek(0, TSeekOrigin.soBeginning);
      Stm.read(GType, SizeOf(GType));
      Stm.read(Sz, SizeOf(Sz));
      if Sz > 0 then
      begin
        m := TMemoryStream.Create;
        try
          m.CopyFrom(Stm, Sz);
          Tst := StreamAsString(m);
          m.seek(0, TSeekOrigin.soBeginning);
          case GType of
            ObjStmNullFlag:
              Exit;
{$IFDEF UseVCLBITMAP}
            ObjStmRegBitMapObj:
              Result := TVclImageTypeDecode.GetVclGraphicObjFromStream(m);
            ObjStmMetaFileObj:
              ;
            ObjStmIconObj:
              Result := TIcon.Create;
            ObjStmJPEGObj:
              Result := TJPEGImage.Create;
            ObjStmGraphEnd:
              Exit;
{$ELSE}
            ObjStmRegBitMapObj:
              Result := TBitMap.Create;
{$ENDIF}
          Else
            Exit;
          end;
          // m.Seek(0, TSeekOrigin.soBeginning);
          // m.Position:=0;
          // Tst:=StreamAsString(m);
          m.Position := 0;
          If Result <> nil then
            Result.LoadFromStream(m);
        finally
          m.Free;
        end;
      end
      else
        FreeAndNil(Result);

      Stm.read(Sz2, SizeOf(Sz2));
      Stm.read(GType, SizeOf(GType));
      if GType <> ObjStmGraphEnd then
        FreeAndNil(Result);
    Finally
      Stm.Free;
    End;
  Except
    FreeAndNil(Result);
    Result := nil;
  end;
end;

function TVideoComsChannel.SetManager(AManager: TObject): Boolean;
begin
  Result := false;
  Try
    FPermHold := true; // TISIndyTCPFullDuplexClient.PermHold
    FPoleInterval := TTimeSpan.FromMinutes(1);
    Result := FManager = AManager;
    if Result then
      Exit;

{$IFNDEF FPC}
    if (FManager <> nil) and (FManager <> AManager) then
      if FManager is TIsMediaCapture then
        TIsMediaCapture(FManager).DropVideoCommsChannel(Self);
{$ENDIF}
    FManager := AManager;
{$IFNDEF FPC}
    if (FManager <> nil) then
      if FManager is TIsMediaCapture then
        TIsMediaCapture(FManager).AddVideoCommsChannel(Self);
{$ENDIF}
    Result := FManager = AManager;
  Except
    on E: Exception do
      ISIndyUtilsException(Self, E.Message);
  End;
end;

class function TVideoComsChannel.StreamAsString(AStrm: TStream): AnsiString;
// From IsStrUtl
var
  Sz: int64;
{$IFNDEF NextGen}
  st: LongInt;
  Rptr: PAnsiChar;
{$ENDIF}
begin
  Sz := AStrm.Size;
  if Sz > 20000000 then
    raise EExceptionIsMedia.Create('StreamAsString 20 Meg Limit');
  Try
    AStrm.seek(0, TSeekOrigin.soBeginning);
{$IFDEF NextGen}
    Result.ReadBytesFrmStrm(AStrm, Sz);
{$ELSE}
    SetLength(Result, Sz);
    Rptr := PAnsiChar(Result);
    st := Sz;
    st := AStrm.read(Rptr[0], st);
    if st < Sz then
      SetLength(Result, st);
{$ENDIF}
  Except
    On E: Exception do
      raise EExceptionIsMedia.Create('StreamAsString Error::' + E.Message);
  End;
end;

Class procedure TVideoComsChannel.StringAsStrm(AData: AnsiString;
  AStm: TStream);
// From IsStrUtl
{$IFNDEF NextGen}
var
  B: PAnsiChar;
{$ENDIF}
begin
  if AStm = nil then
    Exit;

  AStm.seek(0, TSeekOrigin.soBeginning);
{$IFDEF NextGen}
  AData.WriteBytesToStrm(AStm);
{$ELSE}
  B := PAnsiChar(AData);
  AStm.Write(B[0], Length(AData));
{$ENDIF}
end;

procedure TVideoComsChannel.SyncedCheckCloseGraphicWithNil;
Var
{$IFDEF UseVCLBITMAP}
  BitMap: TGraphic;
  // Class Function RecoverGraphic(AData: AnsiString): TGraphic;
{$ELSE}
  BitMap: TBitMap;
  // Class Function RecoverGraphic(AData: AnsiString): TBitMap;
{$ENDIF}
begin
  Try
    If Assigned(FOnInComingGraphic) then
    Begin
      BitMap := nil;
      try
        FOnInComingGraphic(BitMap);
      finally
        FreeAndNil(BitMap);
      end;
    end;
  Except
    On E: Exception do
      ISIndyUtilsException(Self, E, 'Synced#CheckCloseGraphicWithNil');
  End;
end;

procedure TVideoComsChannel.SyncedIncomingGraph;
Var
{$IFDEF UseVCLBITMAP}
  BitMap: TGraphic;
  // Class Function RecoverGraphic(AData: AnsiString): TGraphic;
{$ELSE}
  BitMap: TBitMap;
  // Class Function RecoverGraphic(AData: AnsiString): TBitMap;
{$ENDIF}
begin
  Try
    If Assigned(FOnInComingGraphic) then
    Begin
      BitMap := RecoverGraphic(FLastPayload);
      try
        FOnInComingGraphic(BitMap);
      finally
        FreeAndNil(BitMap);
      end;
    end;
  Except
    On E: Exception do
      ISIndyUtilsException(Self, E, 'Synced#IncomingGraph');
  End;
end;

{$IFDEF UseVCLBITMAP}

Class Function TVideoComsChannel.TestGraphic(AGraph: TGraphic): TGraphic;
{$ELSE}

Class Function TVideoComsChannel.TestGraphic(AGraph: TBitMap): TBitMap;
{$ENDIF}
Var
  Data, Payload: AnsiString;
  // Tst: TMediaCommands;
begin
  Data := PackGraphic(AGraph);
  // Tst := DecodeMediaCommand(Payload, Data);
  Result := RecoverGraphic(Payload);
end;

procedure TVideoComsChannel.WasClosedForcfullyOrGracefully;
Var
  Duration: TTimeSpan;
begin
  if FConnection <> nil then
  Begin
    Duration := FChnlStopWatch.Elapsed;
    ISIndyUtilsException(Self, TextID + '# WasClosedForcfullyOrGracefully ' +
      Duration.ToString);
  end;
  inherited;
end;

function TVideoComsChannel.Write(AData: RawByteString): integer;
begin
  Result := -1;
  Try
    FLastTx := FChnlStopWatch.Elapsed;
    Result := Inherited;
  Except
    On E: Exception do
      ISIndyUtilsException(Self, E.Message);
  End;
end;

Initialization

cVideoInactiveTime := TTimeSpan.FromMinutes(2); // 2 minutes
{$IFDEF NextGen}
MediaCommandArray[OpenTraffic] := '#OpenTraffic!';
MediaCommandArray[CloseTraffic] := '#CloseTraffic!';
MediaCommandArray[AcceptFMXBitmap] := '#AcceptFMXBitmap!';
MediaCommandArray[CloseTxCircuit] := '#CloseCircuit!';
MediaCommandArray[NullMediaCmd] := '#Null!';
{$ENDIF}

end.
