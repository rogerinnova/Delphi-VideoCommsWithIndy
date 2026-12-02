unit FmDummyCammeraImages;
// An FMXApplication which will connect to FmVCLApplicationSrver and send
// if on a Mobile real camera images (Requires configuration and access to server)
// if on Windows Dummy camera images uses localhost
// Initial Form is in directory Had Synchronized returns

interface

uses
  System.SysUtils, System.Types, System.UITypes, System.Classes,
  System.Variants, IniFiles, IsProcCl, System.TimeSpan,
{$IFDEF NEXTGEN}
  IsNextGenPickup,
{$ENDIF}
  FMX.Types, FMX.Controls, FMX.Forms, FMX.Graphics, FMX.Dialogs,
  IsMediaCommsObjs, CommsDemoCommonValues, FMX.Controls.Presentation,
  FMX.StdCtrls, FMX.Media, ISRemoteConnectionIndyTCPObjs,
  IsMobileCaptureDevices, FMX.ListBox, FMX.Edit, FMX.Memo.Types, FMX.ScrollBox,
  FMX.Memo, FMX.Ani;

type
  TFmDummyCamerraForTestingSrvr = class(TForm)
    BtnRestartLink: TButton;
    Timer1: TTimer;
    ImgSent: TImageControl;
    LblImagesSent: TLabel;
    BtnReset: TButton;
    LblCamera: TLabel;
    CmbxServerSel: TComboBox;
    EdtServerUrl: TEdit;
    BtnLinkStatus: TButton;
    BtnLoadLog: TButton;
    MMoLogData: TMemo;
    BtnCloseLog: TButton;
    BtnEcho: TButton;
    BtnStopVideo: TButton;
    BtnAllLogsToServer: TButton;
    BtnPurgeConsoleFiles: TButton;
    PnlBusy: TPanel;
    ImageControl1: TImageControl;
    BitmapAnimation1: TBitmapAnimation;
    procedure BtnRestartLinkClick(Sender: TObject);
    procedure Timer1Timer(Sender: TObject);
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure BtnResetClick(Sender: TObject);
    procedure BtnLinkStatusClick(Sender: TObject);
    procedure BtnCloseLogClick(Sender: TObject);
    procedure BtnLoadLogClick(Sender: TObject);
    procedure BtnEchoClick(Sender: TObject);
    procedure BtnStopVideoClick(Sender: TObject);
    procedure CmbxServerSelChange(Sender: TObject);
    procedure BtnAllLogsToServerClick(Sender: TObject);
    procedure BtnPurgeConsoleFilesClick(Sender: TObject);
  private
    { Private declarations }

    FVideoDisable, FFormInDestroy: boolean;
    FTryInFive, FDelayFormCreateActions: boolean;
    fKnownServers: TStringList;
    FCurSrvConnectionString: string;
    FLogTimer: TThread;
    FImagesActuallySent, FCameraImages, FStep: integer;
    FConnectionToServer: TVideoComsChannel;
    // FConnectionToExtServer, FConnectionFrmExtServer, FConnectionToExtServer2,
    // FConnectionFrmExtServer2: TVideoComsChannel;
    FMediaDevices: TIsMediaCapture;
    Function ConnectionToServer: TVideoComsChannel;
    // Function ConnectionToExtServer(AStep: integer): TVideoComsChannel;
    Procedure ShowLogFile; // Puts Logfile in Memo
    Procedure AllLogsToServer;
    Function MediaDevices: TIsMediaCapture;
    Function SetBusy: boolean;
    Procedure ResetBusy;
    // Procedure IdleUpdate(Sender: TObject; var Done: boolean);
    Procedure LoadIniDetails;
    Procedure SaveIniDetails;
    Procedure DelayedSetup; // Delay some create concepts to allow for Android
    Procedure UpdateConnections;
    Procedure SetLinkStatusOnOneAction(AFrom, ATo: TVideoComsChannel;
      ALink: AnsiString);
    Procedure CommsDestroy(ASender: TObject);

    procedure Test8;
    Procedure ClientConnectedReturn(Sender: TObject);

    Procedure SentBitMapEvent(ABitMap: TBitMap; ASentImages: integer);
    // always sync on OnSendBitmap
    Procedure OnCameraData(ADevice: TCaptureDevice; ATime: TTimeSpan);
  public
    { Public declarations }
  end;

var
  FmDummyCamerraForTestingSrvr: TFmDummyCamerraForTestingSrvr;

implementation

{$R *.fmx}
{ TFmDummyCamerraForTestingSrvr }

uses IsObjectTimeSpanRecording, IsIndyUtils, IsLogging, IsGblLogCheck;

procedure TFmDummyCamerraForTestingSrvr.AllLogsToServer;
Var
  IndexFileName, NewName, OldName, LogPath, SrvFileName: String;
{$IFDEF Debug}
  DebugTxt: AnsiString;
  Txt: Pointer;
  ToSend: integer;
{$ENDIF}
  TxFile: TFileStream;
  CanDelete: boolean;
  FileRec: TSearchRec;
  ControlChn: TISIndyTCPClient;
  Sent: integer;
  Srv: string;
  Port: integer;

begin
  If FCurSrvConnectionString = '' then
    Exit;

  ControlChn := nil;
  if SetBusy then
    try
      If TISIndyTCPBase.ExpandSrvRefCode(FCurSrvConnectionString, Srv, Port)
      then
      Begin
        ControlChn := TISIndyTCPClient.StartAccess(Srv, Port, nil);
      End
      Else
        ControlChn := nil;
      CanDelete := false;
      if ControlChn <> nil then
        if ControlChn.Active then
        Begin
          OldName := ExceptionLogName;
          LogPath:=ExtractFilePath(OldName);
          CanDelete := true;
          Sent := 0;
          IndexFileName := 'FrmMobilPort' + IntToStr(ControlChn.LocalPort);

          if CanDelete then
          Begin
            if FindFirst(ChangeFileExt(OldName, '*.Log'), faNormal, FileRec) = 0
            then
              while CanDelete do
              Begin
                if Sent > 6 then
                  Exit;
                NewName := LogPath+FileRec.Name;
                Try
                 TxFile := TFileStream.Create(NewName,
                  fmopenread + fmShareDenyNone);
                Except
                 On E:Exception do
                  ISIndyUtilsException(self,E,'Unable to Open File '+NewName);
                End;
                  if TxFile<>nil then
                Try
                  inc(Sent);
                  SrvFileName := 'Temp\' + IndexFileName + '-' +
                    FormatDateTime('dd_mmmm-hh_nn_ss.zzz', now) + '.log';
                  CanDelete := ControlChn.PutLargeStreamToServer(TxFile,
                    SrvFileName);
                  if CanDelete then
                    DeleteFile(NewName);
                Finally
                  TxFile.Free;
                End;
                  CanDelete := FindNext(FileRec) = 0;
              End;
            FindClose(FileRec);
          End;
        End;
    Finally
      try
        ControlChn.Free;
      except
      end;
      ResetBusy;
    End;
end;

procedure TFmDummyCamerraForTestingSrvr.BtnAllLogsToServerClick
  (Sender: TObject);
begin
  AllLogsToServer;
end;

procedure TFmDummyCamerraForTestingSrvr.BtnCloseLogClick(Sender: TObject);
begin
  MMoLogData.Visible := false;
end;

procedure TFmDummyCamerraForTestingSrvr.BtnEchoClick(Sender: TObject);
Var
  S, Msr: AnsiString;
  TstClient: TISIndyTCPClient;
begin
  if FConnectionToServer = nil then
    Exit;
  TstClient := nil;
  if SetBusy then
    try
      gblMeterSleep := 0;
      TstClient := TISIndyTCPClient.StartAccess(FConnectionToServer.Address,
        FConnectionToServer.Port);
      S := 'Echo Test';
{$IFNDEF  SuppressIPMetering}
      AddSetMeteredTimeRecAsString(S, 'Echo');
{$ENDIF}
      S := TstClient.EchoFromServer(S);
{$IFNDEF  SuppressIPMetering}
      if SplitMeteredData(S, Msr) then
      begin
        MMoLogData.Lines.Clear;
        MMoLogData.Lines.Add('Echo Response');
        MMoLogData.Lines.Add(S);
        MMoLogData.Lines.Add(#13#10'Metering for ' + TstClient.TextID);
        if not StringsFrmMeteredData(MMoLogData.Lines, Msr) then
          ISIndyUtilsException(self, 'Time Metered Fail Echo');
        MMoLogData.Visible := true;
      end;
{$ENDIF}
    finally
      ResetBusy;
      TstClient.Free;
    end;
end;

procedure TFmDummyCamerraForTestingSrvr.BtnLinkStatusClick(Sender: TObject);
begin
  SetLinkStatusOnOneAction(FConnectionToServer, nil, '')
end;

procedure TFmDummyCamerraForTestingSrvr.BtnLoadLogClick(Sender: TObject);
begin
  // MMoLogData.Visible:=true;
  ShowLogFile;
end;

procedure TFmDummyCamerraForTestingSrvr.BtnPurgeConsoleFilesClick
  (Sender: TObject);
begin
  PurgeConsoleFiles;
end;

procedure TFmDummyCamerraForTestingSrvr.BtnResetClick(Sender: TObject);
begin
  Try
    FreeAndNilDuplexChannel(FConnectionToServer);
    // FreeAndNilDuplexChannel(FConnectionToExtServer);
    // FreeAndNilDuplexChannel(FConnectionFrmExtServer);
    // FreeAndNilDuplexChannel(FConnectionToExtServer2);
    // FreeAndNilDuplexChannel(FConnectionFrmExtServer2);
    FreeAndNil(FMediaDevices);
  Except
    On E: exception do
      ISIndyUtilsException(self, E, 'BtnResetClick');
  End;
end;

procedure TFmDummyCamerraForTestingSrvr.BtnRestartLinkClick(Sender: TObject);
begin
  if ConnectionToServer = nil then
  begin
    FreeAndNil(FMediaDevices);
    BtnRestartLink.Text := 'Retry ' + FormatDateTime('nn:ss', now);
  end
  else
  Begin
    if MediaDevices <> nil then
    Begin
      BtnRestartLink.Text := 'Connected ' + FConnectionToServer.TextID +
        FormatDateTime('   hh:nn:ss', now);
    End
    else
      BtnRestartLink.Text := 'No Camera ' + FormatDateTime('nn:ss', now);
  End;
  EdtServerUrl.Visible := FConnectionToServer = nil;
end;

procedure TFmDummyCamerraForTestingSrvr.BtnStopVideoClick(Sender: TObject);
begin
  FVideoDisable := not FVideoDisable;
  If FMediaDevices <> nil then
    FMediaDevices.ActivateDeactivateVideo(-1, FVideoDisable);
  if FVideoDisable then
    BtnStopVideo.Text := 'Start Video'
  else
    BtnStopVideo.Text := 'Stop Video';
end;

procedure TFmDummyCamerraForTestingSrvr.ClientConnectedReturn(Sender: TObject);
begin
  if FFormInDestroy then
    Exit;
  if Sender is TISIndyTCPClient then
    ISIndyUtilsException(self, 'Connection Made ' +
      TISIndyTCPClient(Sender).TextID)
  Else
    ISIndyUtilsException(self, 'UnExpected Call to ClientConnectedReturn');
end;

procedure TFmDummyCamerraForTestingSrvr.CmbxServerSelChange(Sender: TObject);
Var
  idx: integer;
  sel: string;
begin
  if Sender = CmbxServerSel then
  begin
    idx := CmbxServerSel.ItemIndex;
    if idx > -1 then
      if not SameText(CmbxServerSel.Items[idx], EdtServerUrl.Text) then
        EdtServerUrl.Text := CmbxServerSel.Items[idx];

  end;
end;

procedure TFmDummyCamerraForTestingSrvr.CommsDestroy(ASender: TObject);
begin
  if ASender = FConnectionToServer then
    FConnectionToServer := nil;
  // if ASender = FConnectionToExtServer then
  // FConnectionToExtServer := nil;
  // if ASender = FConnectionFrmExtServer then
  // FConnectionFrmExtServer := nil;
  // if ASender = FConnectionFrmExtServer2 then
  // FConnectionFrmExtServer2 := nil;
  // if ASender = FConnectionFrmExtServer2 then
  // FConnectionFrmExtServer2 := nil;
end;

function TFmDummyCamerraForTestingSrvr.ConnectionToServer: TVideoComsChannel;
Var
  Srv: string;
  Port: integer;
begin
  FTryInFive := false;
  if (EdtServerUrl.Visible) and TISIndyTCPBase.ExpandSrvRefCode
    (EdtServerUrl.Text, Srv, Port) then
    FCurSrvConnectionString := EdtServerUrl.Text
  else if CmbxServerSel.ItemIndex > -1 then
    FCurSrvConnectionString := CmbxServerSel.Items[CmbxServerSel.ItemIndex]
  Else
    FCurSrvConnectionString := '';

  If FCurSrvConnectionString <> '' then
    If TISIndyTCPBase.ExpandSrvRefCode(FCurSrvConnectionString, Srv, Port) then
    Begin
      if FConnectionToServer <> nil then
        if not(SameText(FConnectionToServer.Address, Srv) and
          (FConnectionToServer.Port = Port)) then
          FreeAndNilDuplexChannel(FConnectionToServer);
    End;

  Result := FConnectionToServer;
  Try
    if FConnectionToServer = nil then
      if SetBusy then
        Try
          Try
            if Srv = '' then
            begin
              Srv := 'localhost';
              Port := CListeningPort;
            end;
            FConnectionToServer := TVideoComsChannel.StartAccess(Srv, Port);
            if FConnectionToServer <> nil then
            begin
              FConnectionToServer.PermHold := true;
              // Would also be set by adding a TIsMediaCapture in Setmanager

              FConnectionToServer.OnDestroy := CommsDestroy;
              SaveIniDetails;
            End;
            Result := FConnectionToServer;
          Except
            On E: exception do
            Begin
              ISIndyUtilsException(self, E, 'Failed to connect to ' + Srv +
                ' on port ' + IntToStr(Port));
              FreeAndNil(FConnectionToServer);
            End;
          end;
        Finally
          ResetBusy;
        End;
    Result := FConnectionToServer;
    if FConnectionToServer = nil then
      Exit;

    if FConnectionToServer.ServerSetRefConnection
    // (CDummyCameraLink + IntToStr(Random(9900) + 100)) then
    // 1 chance in 9900 of Rx channels sharing registration
      (CDummyCameraLink + IntToStr(FConnectionToServer.LocalPort)) then
    Begin
      If EdtServerUrl.Visible then
        UpdateConnections;
      EdtServerUrl.Visible := false;
      LblCamera.Text := CDummyCameraLink +
        IntToStr(FConnectionToServer.LocalPort);
    End
    else
    begin
      ISIndyUtilsException(self,
        '# FConnectionToServer Fail ServerSetRefConnection');
      Result := nil;
      FreeAndNil(FConnectionToServer);
      Exit;
    end;
  Except
    On E: exception do
      ISIndyUtilsException(self, E, 'ConnectionToServer');
  End;
end;

procedure TFmDummyCamerraForTestingSrvr.DelayedSetup;
// Delay some create concepts to allow for Android
Var
  LogPurge: TLogFile;
begin
  Try
    LoadIniDetails;
    if fKnownServers = nil then
      Exit;
    LogPurge := nil;
    Try
      Try
        LogPurge := AppendLogFileObject(ExceptionLogName);
        LogPurge.PurgeLogFilesOlderThan := (now - 0.1);
      Finally
        LogPurge.Free;
      End;
    Except
    End;
    TGblRptComs.ReportObjectTypes; // Start Counting
    EdtServerUrl.Text := 'scripts.innovasolutions.com.au:1777'; // For testing
    UpdateConnections;
    GLogISIndyUtilsException := true;
    if ExceptLog = nil then
      OpenAppLogging(true, true, '', GblLogAllChlOpenClose, GlobalTCPLogAllData,
        GblLogPollActions, GblRptRegConnectiononSrvr,
        GblRptSrvrRelayConnectionAttempts);
    ISIndyUtilsException(self, 'DelayedSetup');
    FDelayFormCreateActions := true;
  Except
    On E: exception do
      ISIndyUtilsException(self, E, 'Delay Setup');
  End;
end;

procedure TFmDummyCamerraForTestingSrvr.FormCreate(Sender: TObject);
var
  LogPurge: TLogFile;
begin
  GblRptSendImages := false;
  GblLogAllChlOpenClose := true;
  GblRptTimeoutClear := true;
  GLogISIndyUtilsException := true;
  // OpenAppLogging in Delay if FMX
  LogPurge := nil;
  Try
    Try
      LogPurge := AppendLogFileObject(ExceptionLogName);
      LogPurge.PurgeLogFilesOlderThan := (now - 0.001);
    Finally
      LogPurge.Free;
    End;
  Except
  End;
  FLogTimer := TIsFifteenMinuteLogger.Create;

  // Application.OnIdle := IdleUpdate;
end;

procedure TFmDummyCamerraForTestingSrvr.FormDestroy(Sender: TObject);
begin
  FFormInDestroy := true;
  BtnResetClick(nil);
  FreeAndNil(fKnownServers);
  FLogTimer.Terminate;
  GblIndyComsObjectFinalize;
  TSingletonObjTimeSpanRecording.ReleaseSingletonTimeStats;
end;

// procedure TFmDummyCamerraForTestingSrvr.IdleUpdate(Sender: TObject;
// var Done: boolean);
// Var
// Pic: TBitMap;
// begin
// Done:=true;
// Pic := nil;
// if FMediaDevices <> nil then
// Pic := FMediaDevices.GetOldCommsBitMap(1);
// if Pic <> nil then
// ImgSent.Bitmap.Assign(Pic);
// end;

procedure TFmDummyCamerraForTestingSrvr.LoadIniDetails;
Var
  IniFile: TIniFile;
  i: integer;
  Val: string;
Const
  NullEntry = 'No Val';
begin
  if fKnownServers = nil then
  begin
    fKnownServers := TStringList.Create;
    fKnownServers.OwnsObjects := true;
    fKnownServers.CaseSensitive := false;
  end
  else
    fKnownServers.Clear;
  IniFile := OpenIniFileIS;
  Try
    for i := 0 to 10 do
    Begin
      Val := IniFile.ReadString('Servers', 'Svr' + IntToStr(i + 1), NullEntry);
      if Val <> NullEntry then
        fKnownServers.Add(Val);
    End;
    Val := IniFile.ReadString('Servers', 'CurrentSvr', NullEntry);
    if Val <> NullEntry then
      FCurSrvConnectionString := Val;
  Finally
    IniFile.Free;
  End;
  if fKnownServers.count < 1 then
  begin
    fKnownServers.Add('localhost:1559');
    fKnownServers.Add('solong:1559');
    fKnownServers.Add('scripts.j-lynette.art:1777');
    fKnownServers.Add('192.168.1.92:1559');
    fKnownServers.Add('192.168.1.95:1559');
    fKnownServers.Add('192.168.1.96:1559');
    fKnownServers.Add('192.168.1.94:1559');
    fKnownServers.Add('192.168.20.7:1559');
    SaveIniDetails;
  end;
  if fKnownServers.IndexOf('scripts.j-lynette.art:1777') < 0 then
  begin
    fKnownServers.Insert(0, 'scripts.j-lynette.art:1777');
    SaveIniDetails;
  end;
end;

function TFmDummyCamerraForTestingSrvr.MediaDevices: TIsMediaCapture;
begin
  if SetBusy then
    try
      if FMediaDevices = nil then
      Begin
        FMediaDevices := TIsMediaCapture.Create(1000, 1000,
          false { OnCameraData not Synced } ,
          false { false { No SyncBitMaps ImgLocalCamera is removed } );
        // 1000x1000 bitmap.nosync,nolocalbitmapsync,makedummy);
        // FMediaDevices.SetBitmap(ImgLocalCamera.Bitmap,
        // FMediaDevices.DefaultCameraSelect);
        FMediaDevices.OnSendBitMap := SentBitMapEvent;
        // always sync on OnSendBitmap
        FMediaDevices.SetVideoReturn(OnCameraData,
          FMediaDevices.DefaultCameraSelect);
        FMediaDevices.VideoMaxQueue := 1;
        FVideoDisable := Not false;
        BtnStopVideoClick(nil);
        // FMediaDevices.ActivateDeactivateVideo(-1, FVideoDisable);
        FVideoDisable := false;
      End;
      // FMediaDevices.AddVideoCommsChannel(FConnectionToExtServer);
      FMediaDevices.AddVideoCommsChannel(FConnectionToServer);
    finally
      ResetBusy;
    end;
  Result := FMediaDevices;
end;

procedure TFmDummyCamerraForTestingSrvr.OnCameraData(ADevice: TCaptureDevice;
  ATime: TTimeSpan);
begin
  inc(FCameraImages); // no need to sync
  // Drop - Returns are synced at create
  // LblCamera.Text := 'Camera Images = ' + IntToStr(FCameraImages) + ' as at ' +
  // FormatDateTime('nn:ss.zzz', now);
end;

procedure TFmDummyCamerraForTestingSrvr.ResetBusy;
begin
  PnlBusy.Visible := false;
end;

procedure TFmDummyCamerraForTestingSrvr.SaveIniDetails;
Var
  IniFile: TIniFile;
  i: integer;
  idx: integer;
begin
  if fKnownServers = nil then
    Exit;

  IniFile := OpenIniFileIS;
  Try
    if FCurSrvConnectionString <> '' then
    Begin
      IniFile.WriteString('Servers', 'CurrentSvr', FCurSrvConnectionString);
      idx := fKnownServers.IndexOf(FCurSrvConnectionString);
      If idx < 0 then
        fKnownServers.Insert(0, FCurSrvConnectionString)
      else if idx > 0 then
      begin
        fKnownServers.Delete(idx);
        fKnownServers.Insert(0, FCurSrvConnectionString);
      end;
    End;
    if fKnownServers <> nil then
      for i := 0 to fKnownServers.count - 1 do
        IniFile.WriteString('Servers', 'Svr' + IntToStr(i + 1),
          fKnownServers[i]);
  Finally
    IniFile.Free;
  End;
end;

procedure TFmDummyCamerraForTestingSrvr.SentBitMapEvent(ABitMap: TBitMap;
  ASentImages: integer);
// always sync on OnSendBitmap
begin
  if IsNotMainThread then
    ISIndyUtilsException(self, 'SentBitMapEvent is not Synced');

  if ASentImages > 0 then
    inc(FImagesActuallySent);
  LblImagesSent.Text := IntToStr(FCameraImages) + ' Camera Images of which ' +
    IntToStr(FImagesActuallySent) + ' Images have been sent to ' +
    IntToStr(ASentImages) + ' Channels as at ' +
    FormatDateTime('nn:ss.zzz', now);
  if ABitMap <> nil then
  Begin
    ImgSent.Visible := true;
    ImgSent.Bitmap.Assign(ABitMap);
  End
  else
    ImgSent.Bitmap.Assign(nil);
end;

function TFmDummyCamerraForTestingSrvr.SetBusy: boolean;
begin
  Result := false;
  PnlBusy.Visible := true;
  Application.ProcessMessages;
  Result := true;
end;

procedure TFmDummyCamerraForTestingSrvr.SetLinkStatusOnOneAction(AFrom,
  ATo: TVideoComsChannel; ALink: AnsiString);
Var
  APort, BPort: integer;
  RsltObj: TVideoComsChannel;
  S: AnsiString;
begin
  if SetBusy then
    Try
      BtnLinkStatus.Text := 'No Connection';
      RsltObj := ATo;
      if AFrom = nil then
        APort := 0
      else
      Begin
        RsltObj := AFrom;
        APort := AFrom.LocalPort;
      End;
      if ATo = nil then
        BPort := 0
      else
        BPort := ATo.LocalPort;
      if RsltObj = nil then
        Exit; //

      Case RsltObj.GetLinkStatus(APort, BPort, ALink, S) of
        CoupleError:
          Begin
            BtnLinkStatus.Text := 'CoupleError';
            dec(FStep);
          End;
        NullCouple:
          BtnLinkStatus.Text := 'NullCouple';
        ThisPortExists:
          BtnLinkStatus.Text := 'ThisPortExists';
        ThatPortExists:
          BtnLinkStatus.Text := 'ThatPortExists';
        ThatPortCoupled:
          BtnLinkStatus.Text := 'ThatPortCoupled';
        ThisPortCoupled:
          BtnLinkStatus.Text := 'ThisPortCoupled';
        BothCoupled:
          BtnLinkStatus.Text := 'BothCoupled';
        CoupledTogether:
          BtnLinkStatus.Text := 'CoupledTogether';
        CoupleLinkOK:
          BtnLinkStatus.Text := 'CoupleLinkOK';
      End;
    Finally
      ResetBusy;
    End;
end;

procedure TFmDummyCamerraForTestingSrvr.ShowLogFile;
Var
  Log: TFileStream;
  S: AnsiString;
  Sz: Int64;
begin
  Try
    if FFormInDestroy then
      Exit;
    MMoLogData.Visible := true;
    MMoLogData.Lines.Clear;
    Application.ProcessMessages;
    if FileExists(ExceptionLogName) then
      try
        Log := TFileStream.Create(ExceptionLogName, fmopenread,
          fmShareDenyNone);
        try
          Sz := Log.Size;
{$IFDEF NextGen}
          S.Length := Sz;
          // Log.Read(S, Sz);
{$ELSE}
          SetLength(S, Sz);
          Log.Read(S[1], Sz);
{$ENDIF}
          MMoLogData.Text := 'Log File Data' + crlf + S;
        finally
          Log.Free;
        end;
      Except
        On E: exception do
          ISIndyUtilsException(self, E, 'Log File Read Fail');
      end;

    if ExceptLog <> nil then
      ExceptLog.RollAndFlagNewApplication(true);
  Except
    On E: exception do
      ISIndyUtilsException(self, E, 'Log File Outer loop');
  End;
end;

procedure TFmDummyCamerraForTestingSrvr.Test8;
Var
  Client: TISIndyTCPClient;
  S: String;
  ConnectResults: TStringList;
begin
  ConnectResults := nil;
  Try
    Try
      Try
        Client := TISIndyTCPClient.StartAccess('Localhost',
          CServiceListeningPort, ClientConnectedReturn);
        S := Client.EchoFromServer('Some Ansi Text to echo from server');
        // if not Client.Activate then
        if not Client.Active then
          ISIndyUtilsException(self, 'Failed to connect to localhost:1777 Id=' +
            Client.TextID)
        else
        begin
          S := Client.EchoFromServer('Some Ansi Text to echo from server');
          S := Client.EchoFromServer('Some Ansi Text to echo from server');
          S := Client.EchoFromServer('Some Ansi Text to echo from server');
          S := Client.EchoFromServer('Some Ansi Text to echo from server');
          S := Client.EchoFromServer('Some Ansi Text to echo from server');
          S := Client.EchoFromServer('Some Ansi Text to echo from server');
        end;
        Application.ProcessMessages;

        // Client.Port := CServiceListeningPort;
        S := Client.EchoFromServer('Some Ansi Text to echo from server');
        ISIndyUtilsException(self, S);
        Application.ProcessMessages;
        if Client.Active then
        begin
          ISIndyUtilsException(self, 'Connect to localhost Id=' +
            Client.TextID);
          S := Client.AnsiTransaction('Some Ansi Text to Send to server ' +
            FormatDateTime('ss.zzz', now));
          ISIndyUtilsException(self, S);
          S := Client.SimpleActionExtTransaction
            ('You do not need to Flag a simple action ' +
            FormatDateTime('ss.zzz', now));
          ISIndyUtilsException(self, S);
          S := Client.ServerDetails;
          // MmoInfo.Lines.Add('');
          // MmoInfo.Lines.Add(S);
          ConnectResults := TStringList.Create;
          If Client.ServerConnections(ConnectResults, 'Link a') Then
            ISIndyUtilsException(self, ConnectResults.Text);
          Client.ServerConnections(ConnectResults,
            'Link ' + FormatDateTime('zzz', now));
          ISIndyUtilsException(self, '');
          ISIndyUtilsException(self, S);
        end;
        ISIndyUtilsException(self, '');
        ISIndyUtilsException(self, '');

      Finally
        Client.Free;
      End;
    Except
      On E: exception do
        ISIndyUtilsException(self, E, 'BtnEchoRequestClick');
    End;
    if ConnectResults <> nil then
    Begin
      ISIndyUtilsException(self, ConnectResults.Text);
      ISIndyUtilsException(self, '');
    End;
  Finally
    ConnectResults.Free;
  End;
end;

procedure TFmDummyCamerraForTestingSrvr.Timer1Timer(Sender: TObject);
begin
  Timer1.Enabled := false;
  try
    if not FDelayFormCreateActions then
      DelayedSetup;
    if FConnectionToServer <> nil then
      if not FConnectionToServer.Active then
      Begin
// While Testing
//        if GblLogAllChlOpenClose then
          ISIndyUtilsException(self,
            '#TFmDummyCamerraForTestingSrvr.Timer1Timer Free Inactive Channel::' +
            FConnectionToServer.TextID);
        FreeAndNilDuplexChannel(FConnectionToServer);
      end;
    if FConnectionToServer = nil then
      BtnRestartLink.Text := 'Retry ' + FormatDateTime('nn:ss', now);

    if FConnectionToServer <> nil then
      FTryInFive := false
    else if FTryInFive then
      BtnRestartLinkClick(nil)
    else
      FTryInFive := true;

  finally
    Timer1.Interval := 5000;
    Timer1.Enabled := true;
  end;
end;

procedure TFmDummyCamerraForTestingSrvr.UpdateConnections;
Var
  idx: integer;
  Url: string;
  Port: integer;
begin
  if FCurSrvConnectionString = '' then
    if (FConnectionToServer <> nil) and (FConnectionToServer.Active) then
      FCurSrvConnectionString := FConnectionToServer.EnCodeSrvRefCode
        (FConnectionToServer.Address, FConnectionToServer.Port);

  if FCurSrvConnectionString = '' then
    ISIndyUtilsException(self, 'UpdateConnections FCurrentServer=<>')
  else
  Begin
    If fKnownServers.IndexOf(FCurSrvConnectionString) < 0 then
    begin
      if (FConnectionToServer <> nil) and (FConnectionToServer.Active) then
      Begin
        if FConnectionToServer.ExpandSrvRefCode(FCurSrvConnectionString, Url,
          Port) then
          if SameText(FConnectionToServer.Address, Url) and
            (FConnectionToServer.Port = Port) then
          Begin
            fKnownServers.Insert(0, FCurSrvConnectionString);
            SaveIniDetails;
          End;
      End;
    end;
  End;
  CmbxServerSel.Clear;
  CmbxServerSel.Items.AddStrings(fKnownServers);
  idx := CmbxServerSel.Items.IndexOf(FCurSrvConnectionString);
  if idx >= 0 then
  Begin
    CmbxServerSel.ItemIndex := idx;
    EdtServerUrl.Text := FCurSrvConnectionString;
  End;

  EdtServerUrl.Visible := FConnectionToServer = nil;
end;

end.
