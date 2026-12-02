{$IFDEF FPC}
{$MODE Delphi}
{$I InnovaLibDefsLaz.inc}
{$H+}
{$ELSE}
{$I InnovaLibDefs.inc}
{$ENDIF}
unit ISRemoteConnectionIndyTCPObjs;

{ About Indy
  http://www.indyproject.org/docsite/html/frames.html?frmname=topic&frmfile=index.html

  IDGlobals Useful Functions

  TIdInitializerComponent
  TIdBaseComponent   property                         property                  TCollectionItem on TIdSocketHandles
  TIdComponent
  TIdTCPConnection  IOHandler   TIdIOHandler        FInputBuffer  TIdBuffer;          \/
  Socket    TIdIOHandlerSocket      Binding                   TIdSocketHandle
  TIdIOHandlerStack
  TIdTCPClientCustom
  TIdTCPClient


  Connection  TIdIOHandler   TIdBuffer
  FIdTCPCon.IOHandler.
  Socket  is
  TIdIOHandlerSocket
  TIdIOHandlerStack is a TIdIOHandlerSocket descendant that
  implements the Indy IOHandler framework using a socket handle
  to access TCP/IP protocol stack.
  Binding is
  TIdSocketHandle Ip Address and ports  in a collection TIdSocketHandles


  TIdSocketHandle.Receive (Public)  calls  GStack.Receive(Handle, VBuffer);
  GStack Implements  platform stack

  initialization
  TIdIOHandlerStack.SetDefaultClass; will RegisterIOHandler


  procedure TIdTCPConnection.CreateIOHandler(ABaseType:TIdIOHandlerClass=nil);
  begin
  if Connected then begin
  EIdException.Toss(RSIOHandlerCannotChange);
  end;
  if Assigned(ABaseType) then begin
  IOHandler := TIdIOHandler.MakeIOHandler(ABaseType, Self);
  end else begin
  IOHandler := TIdIOHandler.MakeDefaultIOHandler(Self);
  end;
  ManagedIOHandler := True;
  end;


}

interface

uses
  ISStrUtl,
{$IFDEF MSWINDOWS}
  WinApi.Windows,
{$ENDIF}
{$IFDEF FPC}
  SysUtils, {IOUtils,} Classes,
  // UITypes,
  SyncObjs, IdGlobal, IDStack,
  IsLazarusPickup, IsLazTimeSpan,
{$ELSE}
  System.SysUtils, System.IOUtils, System.Classes, System.UITypes,
  System.SyncObjs,
  {#$IFNDEF  SuppressIPMetering}
  System.TimeSpan, System.Diagnostics,
  {#$ENDIF}
  IdGlobal, IDStack,
{$ENDIF}
  IDIOHandlerSocket, IdException,
  IdSocketHandle, IdIntercept, IdIOHandler,
{$IFDEF NextGen}
  IsNextGenPickup,
{$ENDIF}
  IsArrayLib, ISIndyUtils, IsObjectTimeSpanRecording, IdBaseComponent,
  IdComponent, IdAntiFreezeBase,
  IdTCPConnection, IdTCPClient;

Var
  GlobalThreadCount: integer = 0;
  GlobalContextCount: integer = 0;

Type
  TArrayOfByte = array of Byte;
  TISIndyTCPBase = class;

  TTCPTransactionTypes = ( { GetInxFl, PutInxFl, GetClsIdx, GetLkFl, GetRegObj,
      GetTotalObj, LkUkInxRc, PopObj, PutObj, RegObj, RfshSupInx, DelObj, }
    NewCon, { PartTrnData, } FlgError, FlgNull, FlgEmpty, MvString, MvRawStrm,
    SmpAct, EchoTrans, FullDuplexMode, RdFileTrfBlk, PtFileTrfBlk,
    LogServerData);

  TLinkStates = (CoupleError, RegButNoLinks, NullCouple, ThisPortExists,
    ThatPortExists, ThisPortCoupled, ThatPortCoupled, BothCoupled,
    CoupledTogether, CoupleLinkOK);

  TTxnSzRecord = record
{$IFDEF FPC}
{$ELSE}
    Function AsString: ansistring;
    Procedure FrmChar(aa, ab, ac, ad: AnsiChar);
    Procedure FrmString(aString: ansistring; AOffset: integer = 0);
    // Offset 1 starts on second Char
{$ENDIF}
    case integer of
      0:
        (Sz: UInt32;);
      1:
        (a, b, c, d: Byte;);
      2:
        (low, high: Word;);
  end;

  TISIndyTCPEvent = Procedure(ASender: TObject) of Object;
  TISIndyLogEvent = Procedure(AId, AMsg: string) of Object;
  TComandActionAnsi = Function(ACommand: ansistring;
    ATcpSession: TISIndyTCPBase): ansistring of Object;

  TIsTrackIdTCPClientConnection = Class(TIdTCPClient)
  Private
    FStopWatch: TStopWatch;
  Public
    FOwnerTCPBase: TISIndyTCPBase;
    Constructor Create;
    Destructor Destroy; override;
    Class Function CurrentConnections: integer;
  End;

  TIsMsgBuffer = class(TObject)
    { Use buffer between messages from communication objects and writing to
      Form objects such as Memos
      Form.OnIdle;
      If MsgBuf.MsgToRead(Txt) then
      MmoLogs.Add(Txt }
  Private
    FMsgBfrListLock: TCriticalSection;
    FData: TStringlist;
    Function MsgBfrListLockTryAcquire: Boolean;
  public
    Constructor Create;
    Destructor Destroy; override;
    Procedure AddBuffMsgStr(AMsg: String);
    Procedure AddBuffMsgAnsi(AMsg: ansistring);
    Procedure AddBuffLogMsg(AId, AMsg: String);
    Function MsgToRead(out AMsg: String; AReadLines: integer = 0): Boolean;
  end;

  TISIndyTCPBase = Class(TObject)
  Strict Private
    FConnected: Boolean;
    FTCPLock: TCriticalSection;
    FReadWaitCount: integer;
    FBasePortID: String;
    // Do Not use PortId in Lock Connection as it calls Lock/Unlock
    Procedure ReadRestOfTransaction(Var ABuffer: TIdBytes;
      AFullTransactionDataSz: integer);
    Procedure DecWaitAndProcess;
    Procedure ProcessHeaderWithLeftOver(Var ABuffer: TIdBytes);
    Procedure ProcessHeaderWithoutLeftOver(Var ABuffer: TIdBytes);
  Private
    FTcpLockNo, FThreadID: TThreadID;
    FReadInMainThread: Boolean;
    fPeerPort, FPort: TIdPort;
    fPeerIP, FIP: String;
    FClosedForcfullyOrGracefully: Boolean;
    FFileAccessBasePath: String;
    // FFullDupLogList, FLogList: TStringlist;
    // FLoggingListLock: TCriticalSection; // For async Log messages
    FTotalSessionRead: Int64;
    FLogsMissed, FCountFillBufferErrors: integer;
    FLastData: ansistring;
    FConnectionCounted: Boolean;
{$IFNDEF  SuppressIPMetering}
    FMaxReadTm, FMinReadTm: Double;
    FAveReadTm, FAveReadSumSqs: Double;
    FReadTmSamples: integer;
    Procedure UpdateReadStats(AStartTicks, AEndTicks: TTimeSpan);
{$ENDIF}
    procedure SyncDuplxAction;
    Procedure RefreshBindingDetails;
    procedure SetAddress(const Value: String); Virtual;
    function GetAddress: String; virtual;
    procedure SetPort(const Value: TIdPort); Virtual;
    procedure SetFileAccessBasePath(const Value: String);
    function GetLocalPort: TIdPort;
    procedure DecodeIndyTCPBaseTransStart(Const ABuffer: array of Byte;
      ACharsRead: integer; out ATransactionSize: Longword;
      out AKey, ANewData: ansistring);
    Procedure RecoverReadPosition(var ABuffer: TIdBytes; ACharsRead: integer;
      out ATransactionSize: Longword; out AKey, ANewData: ansistring);
    Function IsValid(AStartOffset: integer; Var ABuffer: TIdBytes;
      ACharsRead: integer; out ATransactionSize: Longword;
      out AKey, ANewData: ansistring): Boolean;
    function CheckOutputData(AData: ansistring): ansistring;
  Protected
    // while testing
    FRecoveredValidData: Boolean;
    FNextWriteBusyDate, FNextReadBusyDate: TTimeSpan;
    FDecWriteCount, FDecReadCount: integer;
    FConnection: TIdTCPConnection;
    // Keep Last Data
    CopyPz: integer;
    FLastTransactionSz: ansistring;
    FLastTransactionKey: ansistring;
    FLastTransactionEnd: ansistring;
    // Keep Last Data
    FNextTransactionData: ansistring;
    FReadDataWaitDiv5: integer;
    FLastLoggedTimeStampError, FHoldDuplexTill, FLastFullDplxIncoming
      : TTimeSpan;
    FCloseOnTimeOut, fFullDuplex: Boolean;
    // False except for TISIndyTCPFullDuplexClient
    FRandomKey: ansistring;
    FOnAnsiStringAction: TComandActionAnsi;
    FClosingTcpSocket, // Disable Synchronize
    FSynchronizeResults: Boolean;
    FOnSimpleDuplexRemoteAction: TComandActionAnsi;
    FOnDestroy: TISIndyTCPEvent;
    FChnlStopWatch: TStopWatch;
    Procedure SyncReturn(AMethod: TThreadMethod); Virtual;
    // function TextThreadDetails: String;
    function GetIPRemote: String; Virtual;
    function GetPort: TIdPort; Virtual;
    function FillBufferWithLeftOver(Var ABuffer: TIdBytes): integer;
    function ReadATransactionRecord(var ATrnctType: TTCPTransactionTypes;
      var AKey: ansistring): ansistring; Virtual;
    function DoFullDuplexIncomingAction(AData: ansistring): Boolean; Virtual;
    function RecoverTrnsString(AData: ansistring): String;
    Procedure SetConnection(AConnection: TIdTCPConnection);
    procedure WasClosedForcfullyOrGracefully; Virtual;
    function CheckConnection: Boolean; Virtual;
    // put byte data as one to three lines in log msg
    function BytesToLogText(const AData: ansistring): String; overload;
    function BytesToLogText(const AData: array of Byte): String; overload;
    procedure SendTransaction(AData: ansistring;
      out ATrnctType: TTCPTransactionTypes;
      out AKey, ANewData: ansistring); virtual;
    // Blocking transaction On full Duplex Session will Wait until readThread Releases
    function Write(AData: RawByteString): integer; Virtual;
    function ReadOneTransToBuffer(var ABuffer: TIdBytes): integer;
    function WaitForData(AWaitTime: integer): Boolean;
    function GetBlockFromServerFileTransaction(const AFileName: ansistring;
      ABlockStart: Int64; ABlockSz: Int32): ansistring;
    function PutBlockToServerFileTransaction(const AFileName,
      ADataBlock: ansistring; ABlockStart: Int64): ansistring;
    // function PackAllBackupFiles: TStrings;
    // function PackFileSnapShotName(const AFileName: ansistring): ansistring;
    // function PackDeleteSnapShot(const AFileName: ansistring): ansistring;
    function DecodeSafeFileTransferPath(ACmdPlusPath: string): ansistring;
    function IsUploadAcceptTempFile(AFileName: string): Boolean;
    function SimpleRemoteAction(const AFunction: ansistring): ansistring;
    Function CheckWriteBusy: Boolean; Virtual;
    Function CheckReadBusy: Boolean; Virtual;
    Function LockConnection: Boolean;
    Function LockConnectionSkt(Out ASocket: TIdIOHandlerSocket): Boolean;
    Function LockConnectionCon(Out AConnection: TIdTCPConnection): Boolean;
    // function DecodeSafeFileTransferPath(ACmdPlusPath: string): ansistring;
    Procedure LockConnectionFree;
    Procedure HandleCoupleSessionDropReferences;
    Procedure ApplicationProcessMessages;
    Procedure SetFullDuplex(Val: Boolean); Virtual;
    // procedure AddFullDuplexLogMessage(TextID, AMsg: String);
    // procedure AddLogMessage(ATextID, AMsg: String);
    procedure CloseConnection; virtual;
    // TWorkBeginEvent Id Component Do Begin Work
    procedure WorkBeginEvent(ASender: TObject; AWorkMode: TWorkMode;
      AWorkCountMax: Int64);
    procedure WorkEndEvent(ASender: TObject; AWorkMode: TWorkMode);
    procedure WorkEvent(ASender: TObject; AWorkMode: TWorkMode;
      AWorkCount: Int64);
    procedure LogTimeStampFail(AData: ansistring; AMessage: string);
  Public
{$IFDEF Debug}
    FIsDebugchnl: Boolean;
    // Set in readloop writeloop and ProcessNextSrvrTransaction
{$ENDIF}
    FCoupledSession: TISIndyTCPBase;
    FOwnsCoupledSession: Boolean;
{$IFNDEF  SuppressIPMetering}
    Function TickStatsAsString: String;
{$ENDIF}
    Constructor Create; virtual;
    Destructor Destroy; override;
    Function FullDuplexDispatch(AData: ansistring; AKey: ansistring
{$IFNDEF NextGen}
      = '' // Not Next Gen
{$ENDIF} ): Boolean; virtual;
    // Non Blocking transaction On full Duplex Session Starts readThread
    Function RemoteAddress: ansistring;
    Function LocalAddress: ansistring;
    function BindingIsLocal(ABind: TIdSocketHandle): Boolean;
    function CallOnLocalSubNet: Boolean;
    function TextID: String; Virtual;
    function PortId: String; Virtual;
    // function ReadFullDuplexLogMessage: String;
    // function ReadLogMessage: String;
    function CloseIsObjGracefully: Boolean;
    Function RecentData(AGap: TTimeSpan): Boolean;
    Class function RawToByteArray(AData: RawByteString): TIdBytes;
    Class function StreamAsString(AStrm: Tstream): ansistring;
    // Procedure LogAMessage(AMsg: String); virtual;
    // Log a message on the server
    Procedure WorkEnableBeginActionEndBreakpoints;
    // Activates Work Action Functions where you can set breakpoints for this specific object
    // procedure AfterConstruction; override;
    Property Address: String read GetAddress write SetAddress;
    Property Port: TIdPort read GetPort write SetPort;
    Property LocalPort: TIdPort read GetLocalPort;
    Property TcpConnection: TIdTCPConnection read FConnection;
    Property FileAccessBase: String read FFileAccessBasePath
      write SetFileAccessBasePath;
    Property ReadDataWaitDiv5: integer read FReadDataWaitDiv5
      write FReadDataWaitDiv5;
    // Time (ms) Waiting for a single Read OneTransaction - FReadDataWaitDiv5
    // Will Cycle 5 times if no data recived  * 5
    // Cycle occures when Timeout raises Exception  and
    // ApplicationProcessMessages is run on each cycle if main thread used
    // Read OneTransaction is called * cReadDataWaitCycles
    // from Read ATransactionRecord
    //
    Property StopWatch: TStopWatch Read FChnlStopWatch;
    Property OnAnsiStringAction: TComandActionAnsi Read FOnAnsiStringAction
      Write FOnAnsiStringAction;
    Property OnDestroy: TISIndyTCPEvent read FOnDestroy write FOnDestroy;
    Class Function ExpandSrvRefCode(Const ACode: string; Out ASrv: String;
      out AServPort: integer): Boolean;
    Class Function EnCodeSrvRefCode(Const ASrv: String;
      AServPort: integer): String;
  End;

  TISIndyTCPClient = Class;
  TNoWaitTCPReturn = procedure(ARtn: TISIndyTCPClient) of object;

  TISIndyTCPClient = class(TISIndyTCPBase)
  Private
    fIdTCPClientCon: TIdTCPClient;
    fDoAfterConnection { , fOnDisconnect } : TISIndyTCPEvent;
    fServerAddress: String;
    fServerPort: integer;
    fInReconnect, fCreatedViaStartAccess: Boolean;
    FDoNotTryAgainUntil: TDateTime;
    { For testing
      procedure WhenConnected(ASender: TIdConnectionIntercept);
      procedure WhenDisConnected(ASender: TIdConnectionIntercept);
      procedure WhenReceive(ASender: TIdConnectionIntercept;
      var ABuffer: TIdBytes);
      procedure WhenSend(ASender: TIdConnectionIntercept; var ABuffer: TIdBytes);
    }
{$IFNDEF  SuppressIPMetering}
    FTimeStampMetering: Boolean;
    procedure SetTimeStampMetering(const Value: Boolean);
{$ENDIF}
    procedure SetAddress(const Value: String); Override;
    function GetAddress: String; Override;
    procedure SetPort(const Value: TIdPort); Override;
    function GetActive: Boolean;
    function IdTCPClientCon(AHost: String; APort: integer): TIdTCPClient;
    procedure SetActive(const Value: Boolean);
    procedure FreeOldSocket(Sender: TObject);
    procedure SetPermHold(const Value: Boolean);
  Protected
    FRtnList: TStrings;
    FRtnData: ansistring;
    FRtnTrnctType: TTCPTransactionTypes;
    FRtnKey: ansistring;
    FPoleInterval, FNextPoll: TTimeSpan;
    FPermHold: Boolean;
    FEncrypted, FNotAuthorized, FSecAuthStatus: Boolean;
    procedure TstServerPoll;
    function Write(AData: RawByteString): integer; override;
    procedure SendTransaction(AData: ansistring;
      out ATrnctType: TTCPTransactionTypes;
      out AKey, ANewData: ansistring); Override;
    procedure WasClosedForcfullyOrGracefully; Override;
    function CheckConnection: Boolean; Override;
    function MakeConnection: Boolean;
    procedure CloseConnection; Override;
    function Reconnect(const ACurrentTransanction: ansistring)
      : Boolean; Virtual;
    Property PermHold: Boolean read FPermHold write SetPermHold;
  Public
    Constructor Create; override;
    Constructor StartAccess(const AServerName: String; APort: integer;
      ADoAfterConnection: TISIndyTCPEvent = nil); virtual;
    Destructor Destroy; override;
    Function EchoFromServer(AData: ansistring): ansistring;
    Function LogTextOnServer(AData: ansistring): ansistring;
    Function SimpleActionExtTransaction(ACommand: ansistring): ansistring;
    Function AnsiTransaction(AData: ansistring): ansistring;
    Function ServerDetails: ansistring;
    Function ServerFilesAvailable(ADirName: ansistring): ansistring;
    Function RestartCommsServer: String;
    Function GetIdleTimeOutFrmServer: integer; // no of seconds
    Function ServerConnections(AResults: TStrings;
      ARegThisValue: ansistring): Boolean;
    Function ServerSetRefConnection(AReferenceValue: ansistring): Boolean;
    // Add  AReferenceValue checks AReferenceValue exists on server
    // Similar to
    // function TISIndyTCPClient.ServerConnections(nil, ARegThisValue: ansistring)
    // But result checks AReferenceValue exists
    Function IsLinked: Boolean;
    Function GetLinkStatus(ALocalPort, ALinkedLocalPort: integer;
      ALinkRef: ansistring; Var Aregistrations: ansistring): TLinkStates;
    Function StringTransaction(aString: String): String;
    Function PollDue: Boolean;
    Function Activate: Boolean;
    Function CopyLargeServerFileToStream(AStream: Tstream;
      const AServerFileName: ansistring): Boolean;
    Function PutLargeStreamToServer(AStream: Tstream;
      const AServerFileName: ansistring): Boolean;
    function TextID: String; override;
    function PortId: String; override;

    // Property OnDisconnect: TISIndyTCPEvent Read fOnDisconnect
    // Write fOnDisconnect;
    Property Active: Boolean read GetActive write SetActive;
    Property DoAfterConnection: TISIndyTCPEvent Read fDoAfterConnection
      Write fDoAfterConnection;
    Property LastNwRtnData: ansistring read FRtnData;
    Property LastNwTransType: TTCPTransactionTypes read FRtnTrnctType;
{$IFNDEF  SuppressIPMetering}
    Property TimeStampMetering: Boolean read FTimeStampMetering
      write SetTimeStampMetering;
{$ENDIF}
  end;

  EExceptionIsExpected = class(Exception)
  end;

  EExceptionIsComsNotExpected = class(Exception)
  end;

  EExceptionIsComsBadStart = class(Exception)
  end;

  TReadThread = class;
  TWriteThread = class;

  TWaitSecondsData = record
    RunningAverageWaitSecs, SumOfSquares: Double;
    NSamples: integer;
    MaxWaitSecs, MinWaitSecs: Double;
    MaxLifeSecs, MinLifeSecs: Double;
    RunningAverageLifeSecs, SumOfSquaresLife: Double;
    Procedure CalAveWaitime(AWait, ALife: Double);
    Function WaitDataAsText: String;
  end;

  TWaitData = class(TObject)
    FData: ansistring;
    FNext: TWaitData;
    // RawInfo: ansistring;
    // For Testing use to show other data related to wait action
    Constructor Create(AData: ansistring);
    Destructor Destroy; override;
    Function Push(AData: ansistring): integer; virtual;
    Function Pop(Var AListHead: TWaitData): TWaitData;
    Class Function ReportWaitTimes: String;
  private
    FStopWatch: TStopWatch;
    FWaitTime, FLifeTime: Double;
  Protected
    FWaitOffset: integer;
  end;

  TNoWaitRtnThrdData = class(TWaitData)
    fNoWaitRtnFunctn: TNoWaitTCPReturn;
    fNoWaitRtnLst: TStrings;
    // ACommand: ansistring;
    Constructor Create(ACommand: ansistring; ARtn: TNoWaitTCPReturn;
      ANoWaitRtnLst: TStrings);
    Function IsValid: Boolean;
    Function Push(AData: ansistring): integer; override;
    Function PushNoWait(ACommand: TNoWaitRtnThrdData): integer;
  end;

  TNoWaitReturnThread = Class(TThread)
  private
    FIdNo: integer;
    FLock: TCriticalSection;
    FSrver: String;
    FPort: integer;
    FIdleCount: integer;
    FPermHold: Boolean;
    FRtnFunction: TNoWaitTCPReturn;
    FTrdTCPClient: TISIndyTCPClient;
    FThreadActive: Boolean;
    FCommands: TWaitData;
    FCurrentQueueOfNWReqLength: integer;
{$IFNDEF  SuppressIPMetering}
    FThreadTimeStampMetering: Boolean;
    procedure SetThreadTimeStampMetering(const Value: Boolean);
{$ENDIF}
    Function LockTryAcquire: Boolean;
    Function TrdTCPClient: TISIndyTCPClient;
    procedure ChnlTerminating(AObj: TObject);
    procedure SyncReturnNW;
    procedure ProcessAndFreeCommand(Var ACommand: TNoWaitRtnThrdData);
    function GetPermHold: Boolean;
    procedure SetPermHold(const Value: Boolean);
  Protected
    procedure TerminatedSet; Override;
    procedure Execute; override;
  Public
    // Create a thread with a unique socket for no wait responses

    // Usage x:=TNoWaitReturnThread.Create(Host,port,AOnTerminate);
    // x.ServerConnectionsNoWait(ResultList,ResultValue6816);
    // ARtnFunction: TNoWaitTCPReturn):
    Constructor Create(ASrver: String; APort: integer;
      AOnTerminate: TNotifyEvent);
    Destructor Destroy; Override;
    Function ServerDetailsNoWait(ARtn: TNoWaitTCPReturn): Boolean;
    Function ServerConnectionsNoWait(AResults: TStrings;
      ARegThisValue: ansistring; ARtn: TNoWaitTCPReturn): Boolean;
    // Run a single command in this unique socket and sychronize
    // returned data with main thread
    Function SimpleActionNoWaitTransaction(ACommand: ansistring;
      ANoWaitRtnLst: TStrings; ARtn: TNoWaitTCPReturn): Boolean;
    Function AddNoWaitCommand(ACommand: TNoWaitRtnThrdData): integer;
    Function ChnlConnectionDetails: String;
    Function TextID: String;
    Procedure SetData(ASrver: String; APort: integer);
    Property PermHold: Boolean read GetPermHold write SetPermHold;
{$IFNDEF  SuppressIPMetering}
    Property ThreadTimeStampMetering: Boolean read FThreadTimeStampMetering
      write SetThreadTimeStampMetering;
{$ENDIF}
  End;

  TISIndyTCPFullDuplexClient = Class(TISIndyTCPClient)
  private
    FRpt50Pops, FMissed50NoWaitSyncCommand, FWriteLoopFail50: integer;
    FWaiting: TWaitData; // Full Duplex Data Waiting
    FNoWaitRtnThrdData: TWaitData; // Actually TNoWaitRtnThrdData;
    FCurNwCommand: TNoWaitRtnThrdData;

    fReadThread: TReadThread;
    fWriteThread: TWriteThread;

    fDplxReadCriticalSectionLock,
    // Locks read transaction and changes to Full Duplex parameter
    fDplxWriteNoWaitCriticalSectionLock
    // Manages NoWait List (FNoWaitRtnThrdData) and Full Duplex Requests (FWaiting)
      : TCriticalSection;
    FCurrentQueueOfRequests, FCurrentQueueOfNWRequests, FLockCount: integer;
    fFDDispFrmWriteThread, fReleaseThreads, FOffThreadDestroy: Boolean;
    // FOnLogMsg: TISIndyLogEvent;
    // The Read thread loops thru read loop until terminated or read loop returns false
    Function ReadLoop: Boolean;
    Function WriteLoop: Boolean;
    Function DplxWriteNoWaitTryLock: Boolean;
    Function AddNoWaitSyncCommand(ACommand: TNoWaitRtnThrdData): integer;
    function DoSimpleDuplexRemoteAction(ACommand: ansistring): ansistring;
    // Sets up a relay service frm TISIndyTCPFullDuplexClient DoSimpleDuplexRemoteAction
    // RemoteServerRelay#IP#Host Address or IP:Port
    Function SetOngoingConnections(AConnectData: ansistring): ansistring;
    Function DropCoupledSession: ansistring;
    Function TrySetFullDuplex: Boolean;
    procedure SetSynchronizeResults(const Value: Boolean);
    procedure SyncReturnDuplxCltNW;
    procedure ProcessAndFreeNwCommand(Var ACommand: TWaitData);
  Protected
    { procedure SendTransaction(AData: ansistring;
      out ATrnctType: TTCPTransactionTypes;
      out AKey, ANewData: ansistring); Override;
      Base level Returns Full Duplex State }
    Procedure SyncReturn(AMethod: TThreadMethod); Override;
    function ProcessNonDuplexIncomingTransaction(Trans, Key: ansistring;
      TrnctType: TTCPTransactionTypes): Boolean; // virtual;
    function ReadATransactionRecord(var ATrnctType: TTCPTransactionTypes;
      var AKey: ansistring): ansistring; override;
    Procedure SetFullDuplex(Val: Boolean); override;
    Function TestTimeStamp(APayload: ansistring; Atest: integer = 5000)
      : Boolean;
    Function MakeTimeStamp: ansistring;
  Public
    Constructor StartAccess(const AServerName: String; APort: integer;
      ADoAfterConnection: TISIndyTCPEvent = nil); override;
    Destructor Destroy; override;
    Function FullDuplexDispatch(AData: ansistring; AKey: ansistring
{$IFNDEF NextGen}
      = '' // Not Next Gen
{$ENDIF} ): Boolean; override;
    Function OffThreadDestroy(DoOnDestroyProcess: Boolean): Boolean;
    // Destroy takes some time as threads need to terminate
    // Use OffThreadDestroy to take this process outside main thread
    // Happens in Rx or TX threads Destroy
    // Procedure LogAMessage(AMsg: String); override;
    Function FullDuplexDispatchNoWait(AData: ansistring;
      AMaxQueue: integer): integer;
    //
    Function DropAllRemoteSessions: Boolean;
    // Disconnect a coupled session at remote end
    // Pass on the drop to any follow on on the follow on
    Function ServerSetLinkConnection(ALinkThisValue: ansistring): Boolean;
    // Link to this ALinkThisValue if Advertised on Server
    Function ServerSetFollowonConnection(const AServerName: String;
      APort: integer): Boolean;
    // Add Follow on Duplex on Server
    Function ServerLinkFromConnectionText(AConnectionText: string): Boolean;
    // Decode  AConnectionText and if it is free call ServerSetLinkConnection

    Function ServerConnectionsNoWait(AResults: TStrings;
      ARegThisValue: ansistring; ARtn: TNoWaitTCPReturn): Boolean;
    Function AnsiTransactionNoWait(AAnsiString: ansistring; AResults: TStrings;
      ARtn: TNoWaitTCPReturn): Boolean;
    Function MessageWaitState: String;

    Class Function RefValueFromConnectionListValue(AListValue: String;
      out IsFree: Boolean): ansistring;
    procedure DropThread(AThread: TThread);
    // Property OnLogMsg: TISIndyLogEvent Read FOnLogMsg write FOnLogMsg;
    // must not sync with main thread
    Property OnSimpleDuplexRemoteAction: TComandActionAnsi
      read FOnSimpleDuplexRemoteAction write FOnSimpleDuplexRemoteAction;
    Property SynchronizeResults: Boolean read FSynchronizeResults
      write SetSynchronizeResults;
    Property PermHold;
  End;

  TISIndyTCPFullDuplexClientClass = Class of TISIndyTCPFullDuplexClient;

  TReadThread = class(TThread)
  private
    FStopWatch: TStopWatch;
  protected
    FTCPConnection: TISIndyTCPFullDuplexClient;
    procedure Execute; override;
  Public
    constructor Create;
    Destructor Destroy; Override;
  end;

  TWriteThread = class(TReadThread)
  protected
    procedure Execute; override;
  end;

  TTimeRec = Record
    Procedure SetValue(Val: TDateTime);
    Function AsString: string;
    Function TransString: ansistring;
    Function FromTransString(AData: ansistring): Boolean;
    Function DelayOfLessThan(ATestMilliSecs: integer;
      ARef: TDateTime = 0.0): Boolean;
    Function DeltaMilliSecs(ARef: TDateTime = 0.0): Double;
    // mSeconds since set time  Default use Now

    case ws: Boolean of
      true:
        (FDateTime: Double);
      False:
        (FData: Array [1 .. 8] of Byte);
  end;
{$IFNDEF  SuppressIPMetering}

  TMeterRecWithFlag = record
    Flag: ansistring;
    TimeRec: TTimeRec;
    Function TimeAgoAsText(ARef: TDateTime): String;
    Function LoadFromTimeStampData(AData: ansistring): Boolean;
  end;

  TArrayOfMeteredTimes = Array of TMeterRecWithFlag;
Function StringsFrmMeteredData(ADataStrings: TStrings;
  ADataIn: ansistring): Boolean;
Function SplitMeteredData(Var AData, AMeteredBit: ansistring): Boolean;
Procedure AddSetMeteredTimeRecAsString(Var AData: ansistring;
  Const AFlag: ansistring);
Function AddMeteredTimeRecAsString(Const AFlag: ansistring): ansistring;
Function ArrayOfMeteredTimes(AData: ansistring): TArrayOfMeteredTimes;
Function PackTransaction(const AData, AEncryptKey: ansistring;
  AAddMetering: Boolean { = false } ): ansistring;
Function PackString(AData: String; AEncryptKey: ansistring;
  AAddMetering: Boolean { = false } ): ansistring;
function PackRawString(AData: ansistring; AEncryptKey: ansistring;
  AAddMetering: Boolean { = false } ): ansistring;
{$ELSE}
function PackTransaction(const AData, AEncryptKey: ansistring): ansistring;
Function PackString(AData: String; AEncryptKey: ansistring): ansistring;
function PackRawString(AData: ansistring; AEncryptKey: ansistring): ansistring;
{$ENDIF}
procedure Encrypt(ABufferSize: Longword; ABufferPointer: pointer;
  AKeySize: Word; AKeyPointer: pointer);
Procedure CopyMemory(ADestination, ASource: pointer; AMemLen: Longword);
// : LongWord;
function DecodeIpAddress(WebAddress: PAnsiChar): ansistring;
function IsIPAddress(var IpAdd: Longword; WebAddress: PAnsiChar): Boolean;

// Potentially Three Lines
// ABC123<>!    Above 127 ^A^B^C^1^2^3^<^>^!
// (^A)(^B)(^C) Above 127 ^(^A)^(^B)^(^C)
// [8E][9F][
// See Also BytesToTextString in IsStrUtl
function BytesToTextString(const ByteData: array of Byte;
  Const AMaxLenth: integer = 50): ansistring; overload;

{$IFDEF NEXTGEN}
{$IFDEF Debug}
Function OpenDebugBreakPointsInAndroid: Boolean;
{$ENDIF}
{$ENDIF}
{$IFDEF NextGen}
// Remote Transaction Keys 3 Chars as functions
{ From Db Implementation
  Function cBuildIndexTransaction: ansistring; // = 'Bit';
  Function cBuildNewLockFileTransaction: ansistring; // = 'Blt';
  Function cClassIndexTransaction: ansistring; // = 'Cit';
  Function cDeleteIndexObjTransaction: ansistring; // = 'Dot';
  Function cGetTotalObjectsTransaction: ansistring; // = 'Got';
  Function cLoadRegisterObjectTransaction: ansistring; // = 'Lrt';
  Function cLockUnlockIndexTransaction: ansistring; // = 'Lut';
  Function cPopStmTransaction: ansistring; // = 'Pot';
  Function cPutStmTransaction: ansistring; // = 'Put';
  Function cRegisterObjectTransaction: ansistring; // = 'Rot';
  Function cRefreshSupIndexList: ansistring; // = 'Rst';
  Function cSaveIndexfileTransaction: ansistring; // = 'Sit';
  Function cPartTransactionData: ansistring; // = 'Ptd';
}
Function cStartConnection: ansistring; // = 'Sct';
Function cSimpleRemoteAction: ansistring; // = 'Smp';
Function cReadFileTransferBlock: ansistring; // = 'FtB';
Function cPutFileTransferBlock: ansistring; // = 'PtB';
Function cReturnError: ansistring; // = 'Err';
Function cIdleFlag: ansistring; // = 'NUL';
Function cMvRawStrm: ansistring;
Function cFullDuplexMode: ansistring; // =
Function cMvStr: ansistring;
Function cLogOnServer: ansistring; // = 'Lsd';
Function cIdleSecsOnServer: ansistring; // = IsS;
Function cReturnEcho: ansistring; // = 'Eco';
Function cNoExistMessage: ansistring; // = ' Does Not Exist'

Function CLinkClosed: ansistring; // ='|' + 'Closed';
Function CLinkFree: ansistring; // = '|' + 'Free';
Function CLinkLinked: ansistring; // ='|' + 'Linked';

Function CRLF: ansistring; // = AnsiChar(#13) + AnsiChar(#10);
Function Lf: ansistring; // = AnsiChar(#10);

{$ELSE}

const
  // Remote Transaction Keys 3 Chars
  { From Db Implementation
    cBuildIndexTransaction: ansistring = 'Bit';
    cBuildNewLockFileTransaction: ansistring = 'Blt';
    cClassIndexTransaction: ansistring = 'Cit';
    cDeleteIndexObjTransaction: ansistring = 'Dot';
    cGetTotalObjectsTransaction: ansistring = 'Got';
    cLoadRegisterObjectTransaction: ansistring = 'Lrt';
    cLockUnlockIndexTransaction: ansistring = 'Lut';
    cPopStmTransaction: ansistring = 'Pot';
    cPutStmTransaction: ansistring = 'Put';
    cRegisterObjectTransaction: ansistring = 'Rot';
    cRefreshSupIndexList: ansistring = 'Rst';
    cPartTransactionData: ansistring = 'Ptd';
    cSaveIndexfileTransaction: ansistring = 'Sit';
  }
  cStartConnection: ansistring = 'Sct';
  cSimpleRemoteAction: ansistring = 'Smp';
  cReadFileTransferBlock: ansistring = 'FtB';
  cPutFileTransferBlock: ansistring = 'PtB';
  cReturnError: ansistring = 'Err';
  cIdleFlag: ansistring = 'NUL';
  cMvStr: ansistring = 'Mvs';
  cMvRawStrm: ansistring = 'MvR';
  cLogOnServer: ansistring = 'Lsd';
  cReturnEcho: ansistring = 'Eco';
  cFullDuplexMode: ansistring = 'FDM';
  cNoExistMessage = ' Does Not Exist';

  CRLF = AnsiChar(#13) + AnsiChar(#10);
  Lf = AnsiChar(#10);

  CLinkClosed = '|' + 'Closed';
  CLinkFree = '|' + 'Free';
  CLinkLinked = '|' + 'Linked';


  // cRemoteLockIndicator:UInt32 = $AAAAAAAA;
{$ENDIF}
{$IFDEF NextGen}

var
{$IFNDEF  SuppressIPMetering}
  cIPTimedMetering: ansistring;
{$ENDIF}
  cRemoteResetServer: ansistring;
  cRemoteServerDetails: ansistring;
  cRemoteServerConnections: ansistring;
  cRemoteServerDropCoupledSession: ansistring;
  cRemoteSetServerRelay: ansistring;
  cServerLink: ansistring;
  cNewIPLink: ansistring;
  cStartTimeStamp: ansistring;
  cEndTimeStamp: ansistring;
  cRecoverRemoteFile: ansistring;
  cRemoteFileSize: ansistring;
  cPutRemoteFile: ansistring;
  cRemoteForceClose: ansistring;
  cRemoteListAvailableFiles: ansistring;

const
{$ELSE}
Const
  cRemoteResetServer: ansistring = 'RemoteResetServer#';
  cRemoteServerDetails: ansistring = 'RemoteServerDetails#';
  cRecoverRemoteFile: ansistring = 'RecoverRemoteFile';
  cRemoteFileSize: ansistring = 'RemoteFileSize';
  cPutRemoteFile: ansistring = 'PutRemoteFile';
  cRemoteForceClose: ansistring = 'RemoteForceClose';
  cRemoteListAvailableFiles: ansistring = 'RemoteFilesAvailable#';
{$IFNDEF  SuppressIPMetering}
  cIPTimedMetering: ansistring = 'IPTimedMetering#';
{$ENDIF}
  cRemoteServerConnections: ansistring = 'RemoteServerConnections#';
  cRemoteServerDropCoupledSession
    : ansistring = 'RemoteServerDropCoupledSession#';
  cRemoteSetServerRelay: ansistring = 'RemoteServerRelay#';
  cServerLink: ansistring = 'SV#';
  // Link to server in RemoteServerConnections by name
  cNewIPLink: ansistring = 'IP#';
  // Generate a full duplex call to IP:Port from server
  cStartTimeStamp: ansistring = 'TStamp#';
  cEndTimeStamp: ansistring = 'ETStamp#';
  cIdleSecsOnServer: ansistring = 'IdleSecsOnServer#';
  cIsLinkedOnServer: ansistring = 'IsThisChnlLinked#';
{$ENDIF}
  CMaxDuplexPacket = 700000000;
  cFnameMarker = 'fn^~}';
  cPersonalityMarker = 'Pr^~}';
  cNoPersonality = 'NO PERSONALITY';
  cEndMarker = 'e~}^';
  cClosing = 'closesocket}~^';
  CVLrgeBusy = 10000000; // Default Busy reporting per hour
  CVListenerBusy = 100000; // Default Busy reporting per hour

Var
  GlobalApplicationProcessMessages: Procedure of Object;
  // Set in inititalize
  cDuplexInactiveTime: TTimeSpan; // = 5 / 24 / 60; // 5 minutes
{$IFDEF FPC}
  c30SecondsDateTime: TDateTime;
{$ELSE}
  c30SecondsDateTime: TTimeSpan;
{$ENDIF}
  // = 0.5 / 24 / 60; // 30 Seconds
  cStart80TransactionAllowence: TTimeSpan; // 5 millisecs
{$IFDEF Debug}
  // GlobalTCPLogAllData: boolean = true;
{$ELSE}
  // GlobalTCPLogAllData: boolean = false;
{$ENDIF}
  GlobalSelectDebugChn: TISIndyTCPBase = nil;
  // Used to Set FIsDebugChn in readloop writeloop and ProcessNextSrvrTransaction
  GlobalSelectDebugTCP: TIdTCPConnection = nil;
  // Set in readloop writeloop and ProcessNextSrvrTransaction if FIsDebugChn
{$IFDEF NEXTGEN}
  cApplicationHandshakeCodeString
    : String = 'Change This String Value to Restrict Access';
function cApplicationHandshakeCode: ansistring; inline;
// ='Change This String Value to Restrict Access';
function cIsLinkedOnServer: ansistring; inline;
function CTransactionStart: AnsiChar; inline; // = '<';
function CTransactionEnd: AnsiChar; inline; // = '>';
{$ELSE}
  cApplicationHandshakeCode
    : ansistring = 'Change This String Value to Restrict Access';
  // Handshake string
  // Changing This String Value will Restrict Access to
  // Applications with the same setting

  CTransactionStart: AnsiChar = '<';
  CTransactionEnd: AnsiChar = '>';
{$ENDIF}

Const
{$IFNDEF  SuppressIPMetering}
  cMeteredTimeSep = '^';
{$ENDIF}
  cTCPClientReadTimeOut = 100; // msecs
  MinTransactionSz = 8;
  cMaxDataChunk = 100000; // 100 KBytes  <> One Megabyte
  DebugStartKey: TDateTime = 4056.4444;

  // SocketAbortTimeout = 5000; // msec
  // StreamTimeout = 5000; // msec
  cReadDataWaitCycles = 10;
{$IFDEF FPC}
Function SzRecAsString(ASzRec: TTxnSzRecord): ansistring;
function SzRecFrmChar(aa, ab, ac, ad: AnsiChar): TTxnSzRecord;
function SzRecFrmString(aString: ansistring; AOffset: integer = 0)
  : TTxnSzRecord;
Procedure FreeAndNilDuplexChannel(Var AChnl: pointer);
{$ELSE}
Procedure FreeAndNilDuplexChannel(const [ref] AChnl
  : TISIndyTCPFullDuplexClient);
{$ENDIF}
Function SpanMult(ATSpan: TTimeSpan; AMultBy: integer): TTimeSpan;
Function GlobalUsageCounts: string;
Procedure GblIndyComsObjectFinalize;
Procedure GlobalReportBadActor(ASrv:TObject; AText:String);

Var
  GblIndyComsInFinalize: Boolean = False;
{$IFNDEF  SuppressIPMetering}
  gblMeterSleep: integer = 1;
{$ENDIF}

implementation

uses IsGblLogCheck, IsNavUtils, IsLogging, IdExceptionCore;
// , IsRemoteDbLib;

type
  TWaitDataArray = array of TWaitSecondsData;

Var
  GlblCountNoWaitReturnThread: integer = 0;
  GlblCountWaitData: integer = 0;
  GlblWaitDataArray: TWaitDataArray;

type

  StrCodeInfoRec = record
    CodePage: Word; // 2
    ElementLength: Word; // 2
    RefCount: integer; // 4
    Length: integer; // 4
  end;

  PStrCodeInfoRec = ^StrCodeInfoRec;

const
  NullStrCodeInfo: StrCodeInfoRec = (CodePage: 0; ElementLength: 0; RefCount: 0;
    Length: 0);

{$IFNDEF  SuppressIPMetering}

Function SplitMeteredData(Var AData, AMeteredBit: ansistring): Boolean;
var
  Idx, SplitLength: integer;
begin
  Result := False;
  AMeteredBit := '';
  Idx := Pos(cIPTimedMetering, AData);
  if Idx < 1 then
    Exit; // Var Adata unchanged

  Result := true;
  Dec(Idx, 2); // Two Spaces;
  SplitLength := Length(AData) - Idx + 1;
  AMeteredBit := Copy(AData, Idx, SplitLength);
{$IFDEF NextGen}
  AData.Length := (Idx - 1);
{$ELSE}
  SetLength(AData, Idx - 1);
{$ENDIF}
end;

Function AddMeteredTimeRecAsString(Const AFlag: ansistring): ansistring;
Var
  TimeData: TTimeRec;
Begin
  TimeData.SetValue(Now);
  Result := cMeteredTimeSep + AFlag + TimeData.TransString;
  if gblMeterSleep > 0 then
    Sleep(gblMeterSleep); // 1 millisecond delay gives consistent results.
  // Surrenders Thread when adding Time stamp.
  // With no Sleep and results erratic.
  // Originally set at 10ms For Testing
End;

Procedure AddSetMeteredTimeRecAsString(Var AData: ansistring;
  Const AFlag: ansistring);
Begin
  if Pos(cIPTimedMetering, AData) < 1 then
    AData := AData + '  ' + cIPTimedMetering; // 2 Spaces
  AData := AData + AddMeteredTimeRecAsString(AFlag);
End;

Function StringsFrmMeteredData(ADataStrings: TStrings;
  ADataIn: ansistring): Boolean;
Var
  DataArray: TArrayOfMeteredTimes;
  Idx: integer;
  RefTime: TDateTime;
Begin
  Result := False;
  try
    RefTime := Now;
    DataArray := ArrayOfMeteredTimes(ADataIn);
    if Length(DataArray) < 1 then
      Exit;
    for Idx := 0 to High(DataArray) do
      ADataStrings.Add(DataArray[Idx].TimeAgoAsText(RefTime));
    Result := true;
  Except
    On E: Exception do
      ISIndyUtilsException('StringsFrmMeteredData', E, ADataIn);
  end;
End;

Function ArrayOfMeteredTimes(AData: ansistring): TArrayOfMeteredTimes;
Var
  Sz: integer;
  // TimeData: TTimeRec;
  Idx, Nxt: integer;
{$IFDEF NextGen}
  SrchS: ansistring;
  SrchChar,
{$ENDIF}
  NxtChar, NxtStart, NxtEnd: PAnsiChar;
  s: ansistring;
  EndLength, TimeRecLength: integer;
Begin
  EndLength := Length(cEndTimeStamp);
  TimeRecLength := Length(cEndTimeStamp) + Length(cEndTimeStamp) +
    SizeOf(Double);
  SetLength(Result, 0);
  Idx := Pos(cIPTimedMetering, AData);
  If Idx < 1 then
    Exit;
{$IFDEF NextGen}
  SrchS := '#^';
  SrchChar := SrchS;
  NxtChar := PAnsiChar(AData[IsFirstChar]);
  NxtChar := StrPos(NxtChar, SrchChar);
{$ELSE}
  NxtChar := @AData[IsFirstChar];
  NxtChar := StrPos(NxtChar, '#^');
{$ENDIF}
  if NxtChar <> nil then
    Inc(NxtChar, 2);
  If Idx < 2 then
    Exit;

  Sz := 0;
  Idx := 0;
  while NxtChar <> nil do
  Begin
    NxtStart := StrPos(NxtChar, PAnsiChar(cStartTimeStamp));
    NxtEnd := StrPos(NxtChar, PAnsiChar(cEndTimeStamp));
    if (NxtStart <> nil) and (NxtEnd <> nil) then
    Begin
      NxtEnd := NxtEnd + EndLength;
      if Idx >= Sz then
      begin
        Inc(Sz, 5);
        SetLength(Result, Sz);
      end;
      while NxtChar < NxtStart do
      begin
        Result[Idx].Flag := Result[Idx].Flag + NxtChar[0];
        Inc(NxtChar);
      end;
{$IFDEF Nextgen}
      s.Length := TimeRecLength;
{$ELSE}
      SetLength(s, TimeRecLength);
{$ENDIF}
      s := Copy(NxtStart, 0, TimeRecLength);
      If Result[Idx].TimeRec.FromTransString(s) then
        Inc(Idx);
    End;

    if NxtEnd <> nil then
      if NxtEnd[0] = '^' then
        Inc(NxtEnd);
    NxtChar := NxtEnd;
  End;
  SetLength(Result, Idx);
  if Idx < 1 then
    Exit;

  { Confirm Progressive times }
  Idx := 1;
  Nxt := Length(Result);
  while Idx < Nxt do
  Begin
    if (Result[Idx - 1].TimeRec.FDateTime - 0.0000001) > Result[Idx].TimeRec.FDateTime
    then
      ISIndyUtilsException('ArrayOfMeteredTimes #Error',
        FormatDateTime('dd mmm hh:nn:ss.zzz', Result[Idx - 1].TimeRec.FDateTime)
        + '>' + FormatDateTime('dd mmm hh:nn:ss.zzz',
        Result[Idx - 1].TimeRec.FDateTime) + ' Data =' + AData);
    Inc(Idx);
  End;

End;
{$ENDIF}

Procedure CopyMemory(ADestination, ASource: pointer; AMemLen: Longword);
// : LongWord;
Const
  BufMax = 2000000000;
Type
  Bfr = Array [0 .. BufMax] of Byte;
  BfrPtr = ^Bfr;
Var
  Src, Dest: BfrPtr;
  i: integer;
begin
  if AMemLen > BufMax then
    raise EExceptionIsComsNotExpected.Create('CopyMemory Length exceeded (' +
      IntToStr(BufMax) + ') Value=' + IntToStr(AMemLen));
  Src := ASource;
  Dest := ADestination;
  for i := 0 to AMemLen - 1 do
    Dest[i] := Src[i];
  // Result:=LongWord(@Dest[i]);
end;

// Total buffer to Ansi string  use StringFromBuffer for part buffer
Function BufferAsAnsi(AWriteBuffer: TIdBytes): ansistring;
{$IFDEF NEXTGEN}
begin
  if AWriteBuffer = nil then
    Result := ''
  else
    Result.CopyBytesFromMemory(@AWriteBuffer[0], Length(AWriteBuffer));
{$ELSE}
Var
  i, Len: integer;
begin
  If AWriteBuffer = nil then
  begin
    Result := '';
    Exit;
  end;

  Len := Length(AWriteBuffer);
  SetLength(Result, Len);
  // For i := 1 to Length(AWriteBuffer) do
  // Result[i] := AnsiChar(AWriteBuffer[i - 1]);
  if Len > 0 then
    CopyMemory(@Result[1], @AWriteBuffer[0], Length(AWriteBuffer));
{$ENDIF}
end;

// See also BufferAsAnsi
function StringFromBuffer(Const ABuffer: array of Byte; AStart, ACount: integer)
  : ansistring; overload;
var
  ActCount, Len: integer;
begin
  Result := '';
  Len := Length(ABuffer);
  If Len < 1 then
    Exit;

  ActCount := Len - AStart;

  if ActCount > ACount then
    ActCount := ACount;

  if ActCount > 0 then
  begin
{$IFDEF NextGen}
    Result.CopyBytesFromMemory(@ABuffer[AStart], ActCount);
{$ELSE}
    SetLength(Result, ActCount);
    CopyMemory(@Result[1], @ABuffer[AStart], ActCount);
{$ENDIF}
  end
  else
    Exit;
end;
{$IFNDEF FPC}

function StringFromBuffer(Const ABuffer: TIdBytes; AStart, ACount: integer)
  : ansistring; overload;
Type
  TAb = Array of Byte;
Var
  LBuffer: TAb;
Begin
  Result := '';
  If Length(ABuffer) < 1 then
    Exit;
  LBuffer := TAb(ABuffer);
  Result := StringFromBuffer(LBuffer, AStart, ACount);
End;
{$ENDIF}

Function BufferPosB(ATst: Byte; Var ACurPos: integer; BufferSz: integer;
  ABuffer: array of Byte): integer;
Var
  i, Len: integer;
begin
  Result := -1;
  Len := Length(ABuffer);
  if Len <> BufferSz then
    ISIndyUtilsException('BufferPosB', IntToStr(Len) + ':Len<>BufferSz:' +
      IntToStr(BufferSz));
  if BufferSz > 5000000 then
    ISIndyUtilsException('BufferPosB', IntToStr(BufferSz) +
      ':BufferSz>5000000');
  if (Len <> BufferSz) or (BufferSz > 500000) then
    Exit;

  i := ACurPos;
  if i < 0 then
    i := 0;

  while (i < BufferSz) and (Result < 0) do
  Begin
    if ABuffer[i] = ATst then
      Result := i
    else
      Inc(i);
  End;

  if Result > 0 then
    if (i < BufferSz - 1) then
      ACurPos := i + 1
    else
      i := 0;
end;

Function BufferPosAC(ATst: AnsiChar; Var AStart: integer; BufferSz: integer;
  ABuffer: array of Byte): integer;
Begin
  Result := BufferPosB(Ord(ATst), AStart, BufferSz, ABuffer);
End;

function BytesToTextString(const ByteData: array of Byte;
  Const AMaxLenth: integer = 50): ansistring; overload;
Var
  Len: integer;
  Data: ansistring;
begin
  Result := '';
  Len := Length(ByteData);
  if Len < 1 then
    Exit;
  if Len > AMaxLenth then
    Len := AMaxLenth;
  Data := StringFromBuffer(ByteData, 0, Len);
  Result := BytesToTextString(Data, Len);
end;

{$IFDEF FPC}

Procedure FreeAndNilDuplexChannel(Var AChnl: pointer);
Begin
  Try
    if AChnl <> nil then
      TISIndyTCPFullDuplexClient(AChnl).OffThreadDestroy(true);
  Except
    On E: Exception do
      ISIndyUtilsException('F&Nil', E, 'FreeAndNilDuplexChannel');
  End;
  AChnl := nil;
End;

// procedure FreeAndNil(var obj);
// var
// temp: tobject;
// begin
// temp:=tobject(obj);
// pointer(obj):=nil;
// temp.free;
// end;

{$ELSE}

Procedure FreeAndNilDuplexChannel(const [ref] AChnl
  : TISIndyTCPFullDuplexClient);
Begin
  Try
    if AChnl <> nil then
      AChnl.OffThreadDestroy(False);
  Except
    On E: Exception do
      ISIndyUtilsException('F&Nil', E, 'FreeAndNilDuplexChannel');
  End;

  TObject(pointer(@AChnl)^) := nil;
End;
{$ENDIF}

function DecodeIpAddress(WebAddress: PAnsiChar): ansistring;
// IpAdd from  inet_addr >> If no error occurs, inet_addr returns an unsigned long containing a suitable binary representation of the Internet address given. If the passed-in AnsiString does not contain a legitimate Internet address, for example if a portion of an "a.b.c.d" address exceeds 255, inet_addr returns the value INADDR_NONE.
var
  s: ansistring;

begin
  s := WebAddress;
  Try
    TIdStack.IncUsage;
    Result := GStack.ResolveHost(s);
  Finally
    TIdStack.DecUsage;
  End;
end;

function IsIPAddress(var IpAdd: Longword; WebAddress: PAnsiChar): Boolean;
// IpAdd from  inet_addr >> If no error occurs, inet_addr returns an unsigned long containing a suitable binary representation of the Internet address given. If the passed-in AnsiString does not contain a legitimate Internet address, for example if a portion of an "a.b.c.d" address exceeds 255, inet_addr returns the value INADDR_NONE.
var
  s: String;

begin
  Result := False;
  s := WebAddress;
  if Trim(s) = '' then
    Exit;
  if Pos('.', s) < 2 then
    Exit;

  Try
    TIdStack.IncUsage;
    Result := GStack.IsIP(s);
  Finally
    TIdStack.DecUsage;
  End;
end;

{$IFDEF NEXTGEN}

function CTransactionStart: AnsiChar; inline; // = '<';
begin
  Result := '<';
end;

function CTransactionEnd: AnsiChar; inline; // = '>';
begin
  Result := '>';
end;

Function cApplicationHandshakeCode: ansistring; inline;
// ='Change This String Value to Restrict Access';
begin
  Result := cApplicationHandshakeCodeString;
end;

function cIsLinkedOnServer: ansistring; inline;
Begin
  Result := 'IsThisChnlLinked#';
End;
{$ENDIF}
{$IFDEF NEXTGEN}
{$IFDEF Debug}

Function OpenDebugBreakPointsInAndroid: Boolean;
begin
  Result := true;
end;
{$ENDIF}
{$ENDIF}

Function DebugNonRandomKey: ansistring;
begin
  Result := 'AOAOAOAOA';
end;

function StrCodeInfo(const s: RawByteString): StrCodeInfoRec; overload; inline;
var
  AtS: NativeInt;
begin
  AtS := NativeInt(s);
  if AtS = 0 then
    Result := NullStrCodeInfo
  else
    Result := PStrCodeInfoRec(AtS - 12)^
end;

function StrCodeInfo(const s: UnicodeString): StrCodeInfoRec; overload; inline;
var
  AtS: NativeInt;
begin
  AtS := NativeInt(s);
  if AtS = 0 then
    Result := NullStrCodeInfo
  else
    Result := PStrCodeInfoRec(AtS - 12)^
end;

function CompressedUnicode(const AUCode: UnicodeString): ansistring;
// Contains Ascii version of Unicode but '' if 2 byte characters found
// Reverse of DeCompressUnicode
// Byte Contents Drops nulls in uncode
{$IFDEF NextGen}
begin
  Result.CompressedUnicode(AUCode);
{$ELSE}
var
  Ri, Ui: integer;
  Nxt, Dest: PAnsiChar;
  R: StrCodeInfoRec;
begin
  R := StrCodeInfo(AUCode);
  if R.Length < 1 then
    Result := ''
  else
  begin
    if R.CodePage <> DefaultUnicodeCodePage then
      raise EExceptionIsComsNotExpected.Create('Non Unicode Unicode');
    SetLength(Result, R.Length);
    // AllDone:=r.Length-1;
    Nxt := @AUCode[1];
    Dest := @Result[1];
    Ri := 0;
    Ui := 0;
    while (Nxt[Ui + 1] = AnsiChar(0)) and (Ri < R.Length) do
    begin
      Dest[Ri] := Nxt[Ui];
      Inc(Ui, 2);
      Inc(Ri);
    end;
    if Ri < R.Length then
      Result := '';
  end;
{$ENDIF}
end;

function DeCompressUnicode(const AAnsiCode: RawByteString): UnicodeString;
// Reverse of CompressedUnicode
// Byte Contents inserted nulls
{$IFDEF NextGen}
begin
  Result := AAnsiCode;
{$ELSE}
var
  Ri, Ai: integer;
  Nxt, Dest: PAnsiChar;
  R: StrCodeInfoRec;
begin
  R := StrCodeInfo(AAnsiCode);
  if R.Length < 1 then
    Result := ''
  else
  begin
    if R.CodePage = DefaultUnicodeCodePage then
      raise EExceptionIsComsNotExpected.Create('Unicoded non Unicode');
    SetLength(Result, R.Length);
    Nxt := @AAnsiCode[1];
    Dest := @Result[1];
    Ri := 0;
    Ai := 0;
    while (Ai < R.Length) do
    begin
      Dest[Ri + 1] := AnsiChar(0);
      Dest[Ri] := Nxt[Ai];
      Inc(Ai);
      Inc(Ri, 2);
    end;
  end;
{$ENDIF}
end;

function UnicodeAsAnsi(const AUCode: UnicodeString): ansistring;
// Bypasses Conversion Routines Byte for Byte conversion Unicode Length 10 = Ansi len 20
// For std Unicode with actual AnsiChars every second byte in new string will be a null
// Byte Contents unchanged

var
  R: StrCodeInfoRec;
{$IFNDEF NextGen}
  MemLen: integer;
  Nxt, Dest: pointer;
{$ENDIF}
  // RstAnsiCode:RawByteString;
begin
  // RstAnsiCode:= AAnsiCode;
  // SetCodepage(RstAnsiCode,DefaultUnicodeCodePage,false);
  // Result:=RstAnsiCode;
  R := StrCodeInfo(AUCode);
  if R.Length < 1 then
    Result := ''
  else
  begin
    // if R.CodePage<>DefaultUnicodeCodePage then
    // raise EExceptionIsComsNotExpected.Create('Error Message');
    // ULen:=Length(AUCode);

    // if R.CodePage<>DefaultUnicodeCodePage then
    // raise EExceptionIsComsNotExpected.Create('Error Message');

{$IFDEF NextGen}
    Result.UnicodeAsAnsi(AUCode);
{$ELSE}
    MemLen := R.ElementLength * R.Length;
    SetLength(Result, MemLen);
    Nxt := @AUCode[1];
    Dest := @Result[1];
    CopyMemory(Dest, Nxt, MemLen);
{$ENDIF}
  end;
end;

function AnsiAsUnicode(const AAnsiCode: RawByteString): UnicodeString;
// Reinstates String following UnicodeAsAnsi
// Bypasses Conversion Routines
// Byte Contents unchanged
{$IFDEF NextGen}
begin
  Result := AAnsiCode.RecoverFullUnicode;
{$ELSE}
var
  MemLen, ULen: integer;
  R: StrCodeInfoRec;
  Nxt, Dest: pointer;
begin
  R := StrCodeInfo(AAnsiCode);
  if R.Length < 1 then
    Result := ''
  else
  begin
    // if R.CodePage=DefaultUnicodeCodePage then
    // raise EExceptionIsComsNotExpected.Create('Error Message');

    MemLen := R.ElementLength * R.Length;
    if (MemLen mod 2) > 0 then
      Inc(MemLen);
    // now points to null terminator

    ULen := MemLen div 2;
    SetLength(Result, ULen);
    Nxt := @AAnsiCode[1];
    Dest := @Result[1];
    CopyMemory(Dest, Nxt, MemLen);
  end;
{$ENDIF}
end;

function BufferFromString(aString: ansistring; AStart, ACount: integer)
  : TArrayOfByte;
var
  ActCount: integer;
begin
  ActCount := Length(aString) - AStart + 1;
  if ActCount > ACount then
    ActCount := ACount;
  if ActCount > 0 then
  begin
    SetLength(Result, ActCount);
{$IFDEF NEXTGEN}
    CopyMemory(@Result[0], pointer(aString), ActCount);
{$ELSE}
    CopyMemory(@Result[0], @aString[AStart], ActCount);
{$ENDIF}
  end
  else
    SetLength(Result, 0);
end;

function DecodeTransactionTCPType(const AKey: ansistring): TTCPTransactionTypes;
var
  s: string;
begin
  if AKey = '' then
  Begin
    Result := FlgEmpty;
    Exit;
  End;

  if Length(AKey) <> 3 then
    raise EExceptionIsComsNotExpected.Create
      ('DecodeTransactionTCPType =' + AKey);

  Result := FlgNull;
  if AKey = cStartConnection then
    Result := NewCon
    // Order by Priorty
  else if AKey = cFullDuplexMode then
    Result := FullDuplexMode
  else if AKey = cSimpleRemoteAction then
    Result := SmpAct
  else if AKey = cMvStr then
    Result := MvString
  else if AKey = cMvRawStrm then
    Result := MvRawStrm
  else if AKey = cReadFileTransferBlock then
    Result := RdFileTrfBlk
  else if AKey = cPutFileTransferBlock then
    Result := PtFileTrfBlk
  else if AKey = cReturnEcho then
    Result := EchoTrans
  else if AKey = cReturnError then
    Result := FlgError
  else if AKey = cLogOnServer then
    Result := LogServerData
  else if AKey = cIdleFlag then
    Result := FlgNull
  else
  Begin
    s := AKey;
    raise EExceptionIsComsNotExpected.Create('DecodeTransactionTCPType::<'
      + s + '>');
  End;
end;

{$IFNDEF  SuppressIPMetering}

Function PackTransaction(const AData, AEncryptKey: ansistring;
  AAddMetering: Boolean): ansistring;
{$ELSE}

function PackTransaction(const AData, AEncryptKey: ansistring): ansistring;
{$ENDIF}
var
  Txn: TTxnSzRecord;
  s: ansistring;
{$IFDEF NEXTGEN}
  PtrSData: pointer;
{$ENDIF}
  i: LongInt;
  TxnType: TTCPTransactionTypes;

begin
  TxnType := SmpAct;
  try
{$IFDEF NextGen}
    i := AData.Length - 3;
{$ELSE}
    i := Length(AData) - 3;
{$ENDIF}
    try
      if i < 0 then
      begin
        s := cSimpleRemoteAction + AData;
        i := i + 3;
      end
      else
        s := AData;
{$IFDEF FPC}
      uniquestring(s);
{$ENDIF}
{$IFDEF NextGen}
      TxnType := DecodeTransactionTCPType(s[0] + s[1] + s[2]);
{$ELSE}
      TxnType := DecodeTransactionTCPType(s[1] + s[2] + s[3]);
{$ENDIF}
      Txn.Sz := i;

{$IFNDEF  SuppressIPMetering}
      if AAddMetering then
        if TxnType <> NewCon then
          if s <> 'NUL' then
          begin
            AddSetMeteredTimeRecAsString(s, 'MC');
            Txn.Sz := Length(s) - 3;
          End;
{$ENDIF}
    except
      s := cSimpleRemoteAction + AData;
{$IFDEF NextGen}
      Txn.Sz := s.Length - 3;
{$ELSE}
      Txn.Sz := Length(s) - 3;
{$ENDIF}
    end;
{$IFDEF fpc}
    uniquestring(s);
{$ENDIF}
    { encrypt }
{$IFDEF NEXTGEN}
    PtrSData := pointer(Int64(pointer(s)) + 3);
{$ENDIF}
    if (AEncryptKey <> '') and (Length(s) > 3) and
      not(TxnType in [FlgError, NewCon]) then
{$IFDEF NEXTGEN}
      Encrypt(s.Length - 3, PtrSData, AEncryptKey.Length, pointer(AEncryptKey));
{$ELSE}
      Encrypt(Length(s) - 3, @s[4], Length(AEncryptKey), @AEncryptKey[1]);
{$ENDIF}
    { /encrypt }
{$IFDEF FPC}
    Result := CTransactionStart + SzRecAsString(Txn) + s + CTransactionEnd;
{$ELSE}
    Result := CTransactionStart + Txn.AsString + s + CTransactionEnd;
    // Revert to Test
    // Encrypt(Length(s) - 3, @s[4], Length(AEncryptKey), @AEncryptKey[1]);
{$ENDIF}
  except
    on E: Exception do
      raise EExceptionIsComsNotExpected.Create('PackTransaction::<' + AData +
        '>key=' + BytesToTextString(AEncryptKey) + ' Message::' + E.Message);
  end;
end;

{$IFNDEF  SuppressIPMetering}

function PackRawString(AData: ansistring; AEncryptKey: ansistring;
  AAddMetering: Boolean): ansistring;
Begin
  Result := PackTransaction(cMvRawStrm + AData, AEncryptKey, AAddMetering);
End;

Function PackString(AData: String; AEncryptKey: ansistring;
  AAddMetering: Boolean): ansistring;
{$ELSE}

function PackRawString(AData: ansistring; AEncryptKey: ansistring): ansistring;
Begin
  Result := PackTransaction(cMvRawStrm + AData, AEncryptKey);
End;

Function PackString(AData: String; AEncryptKey: ansistring): ansistring;
{$ENDIF}
var
  DSend: ansistring;

begin
  DSend := CompressedUnicode(AData);
  if DSend <> '' then
    DSend := cMvStr + 'AA' + DSend
  else
    DSend := cMvStr + 'UU' + UnicodeAsAnsi(AData);

{$IFNDEF  SuppressIPMetering}
  Result := PackTransaction(DSend, AEncryptKey, AAddMetering);
{$ELSE}
  Result := PackTransaction(DSend, AEncryptKey);
{$ENDIF}
End;

{ TISIndyTCPClient }

function TISIndyTCPClient.Activate: Boolean;
begin
  Try
    Result := Active;
    if not Result then
      if (fServerAddress <> '') and (fServerPort > 0) then
        if fInReconnect or not fCreatedViaStartAccess then
        Begin
          if fIdTCPClientCon <> nil then
            WasClosedForcfullyOrGracefully;
          If IdTCPClientCon(fServerAddress, fServerPort) <> nil then
            // use create
            if fIdTCPClientCon.Connected then
            Begin
              Result := true;
              SetConnection(fIdTCPClientCon);
            End;
        end;
  except
    On E: Exception do
    Begin
      ISIndyUtilsException(Self, E, 'Activate Exception:: ID=' + TextID);
      Result := False;
    end;
  end;
end;

function TISIndyTCPClient.AnsiTransaction(AData: ansistring): ansistring;
Var
  TrnsType: TTCPTransactionTypes;
  Key: ansistring;
begin
  SendTransaction(PackRawString(AData, FRandomKey{$IFNDEF  SuppressIPMetering}
    , TimeStampMetering)
{$ELSE}
    )
{$ENDIF}
    , TrnsType, Key, Result);
end;

Function TISIndyTCPClient.CheckConnection: Boolean;
begin
  if Not Active then
    If FDoNotTryAgainUntil < Now Then
      Reconnect('');
  Result := Active;
end;

procedure TISIndyTCPClient.CloseConnection;
Var
  LConnection: TIdTCPConnection;
begin
  ApplicationFlagThreadMsg('TISIndyTCPClient.CloseConnection');

  if LockConnectionCon(LConnection) then
  Begin
    if LConnection <> fIdTCPClientCon then
      ApplicationFlagThreadMsg
        ('TISIndyTCPClient.CloseConnection FConnection <> fIdTCPClientCon')
    else
      LConnection.Disconnect;
  End;
  WasClosedForcfullyOrGracefully;
end;

function TISIndyTCPClient.CopyLargeServerFileToStream(AStream: Tstream;
  const AServerFileName: ansistring): Boolean;
var
  Rtn, Key, Trans: ansistring;
  Sz, NxtBlock: Int64;
  BlockSz, DataSize: Int32;
  TrnsType: TTCPTransactionTypes;

begin
  Result := False;
  if AServerFileName = '' then
    Exit;
  if AStream = nil then
    Exit;
  CheckConnection;

  Trans := PackTransaction(SimpleRemoteAction(cRemoteFileSize + '^' +
    AServerFileName), FRandomKey{$IFNDEF  SuppressIPMetering}
    , TimeStampMetering)
{$ELSE}
    )
{$ENDIF};
  SendTransaction(Trans, TrnsType, Key, Rtn);
  Sz := StrToIntDef(Rtn, 0);
  if Sz = 0 then
    raise EExceptionIsExpected.Create('No Remote File :: ' + AServerFileName);

  BlockSz := cMaxDataChunk;
  DataSize := BlockSz;
  NxtBlock := 0;

  while (NxtBlock < Sz - 1) and (DataSize = BlockSz) do
  begin
    Trans := PackTransaction(GetBlockFromServerFileTransaction(AServerFileName,
      NxtBlock, BlockSz), FRandomKey{$IFNDEF  SuppressIPMetering}
      , TimeStampMetering)
{$ELSE}
      )
{$ENDIF};
    SendTransaction(Trans, TrnsType, Key, Rtn);
    DataSize := Length(Rtn);
{$IFDEF NextGen}
    Rtn.WriteBytesToStrm(AStream, DataSize);
{$ELSE}
    AStream.Write(Rtn[1], DataSize);
{$ENDIF}
    NxtBlock := NxtBlock + DataSize;
  end;
  Result := NxtBlock = Sz;
end;

constructor TISIndyTCPClient.Create;
begin
  Inherited;
  ReadDataWaitDiv5 := 200;
  // ms
  FCloseOnTimeOut := true;
end;

destructor TISIndyTCPClient.Destroy;
Var
  Duration: TTimeSpan;
  Socket: TIdIOHandlerSocket;
  LConnection: TIdTCPConnection;
begin
  FClosingTcpSocket := true;
  Duration := FChnlStopWatch.Elapsed;
  LConnection := nil;
  Try
    try
      if LockConnection then
        Try
          If LockConnectionSkt(Socket) then
            Socket.Close;
          FConnection := nil;
          LConnection := fIdTCPClientCon; // Localize
          fIdTCPClientCon := nil;
        Finally
          LockConnectionFree;
        End;
      // Client owns socket connection
      LConnection.Free;
      if GblLogAllChlOpenClose then
        ISIndyUtilsException(Self, '#' + 'Closing/Destroy :' + TextID +
          ' After ' + Duration.ToString);
    finally
      inherited;
    end;
  Except
    On E: Exception do
      ApplicationFlagThreadMsg(Self, E, 'TISIndyTCPClient.Destroy');
  End;
end;

function TISIndyTCPClient.EchoFromServer(AData: ansistring): ansistring;
Var
  SendData: ansistring;
  Rtn: TTCPTransactionTypes;
  KeyTxt: ansistring;

begin
  if not CheckConnection then
    Exit;
  Result := 'BooHoo';
  SendData := PackTransaction(cReturnEcho + AData,
    FRandomKey{$IFNDEF  SuppressIPMetering}
    , TimeStampMetering)
{$ELSE}
    )
{$ENDIF};
  SendTransaction(SendData, Rtn, KeyTxt, Result);
  if KeyTxt <> cReturnEcho then
    raise EExceptionIsComsNotExpected.Create('KeyTxt:' + KeyTxt + '<>' +
      cReturnEcho);
  if GlobalTCPLogAllData then
    ISIndyUtilsException(Self, '#' + ' Echo Data= ' + Result);
end;

procedure TISIndyTCPClient.FreeOldSocket(Sender: TObject);
Var
  SType: string;
  Socket: TIdIOHandlerSocket;
begin
  Try
    if Sender Is TObject then
      SType := Sender.ClassName
    Else
      SType := 'Null Object';

    if GblLogAllChlOpenClose then
      ISIndyUtilsException(Self, '#' + 'FreeOldSocket ' + SType + '>>'
        + TextID);

    if Sender <> nil then
      if (Sender = FConnection) Or (Sender = fIdTCPClientCon) then
      Begin
        if LockConnection then
          Try
            ISIndyUtilsException(Self,
              'FreeOldSocket closing Existing Channel');
            if FConnection is TIsTrackIdTCPClientConnection then
              TIsTrackIdTCPClientConnection(FConnection).FOwnerTCPBase := nil;
            FConnection := nil;
            if fIdTCPClientCon <> nil then
            begin
              fIdTCPClientCon.OnDisconnected := nil;
              fIdTCPClientCon := nil;
            end;
          Finally
            LockConnectionFree;
          End
        Else
          ApplicationFlagThreadMsg(Self, 'No Lock FreeOldSocket');
        Free;
        Exit;
      End;

    if (Sender is TIdIOHandler) or (Sender is TIdTCPConnection) then
      Try
        ApplicationFlagThreadMsg(Sender, 'FreeOldSocket Sender.Free ' + SType);
        Sender.Free
      Except
        On E: Exception do
          ApplicationFlagThreadMsg(Sender, E,
            'FreeOldSocket Sender.Free' + SType);
      End
    else
      ISIndyUtilsException(Self, 'FreeOldSocket Bad Type:=' + SType);
  Except
    On E: Exception Do
      ISIndyUtilsException(Self, E, 'FreeOldSocket ' + SType);
  End;
end;

function TISIndyTCPClient.GetActive: Boolean;
Var
  Socket: TIdIOHandlerSocket;
begin
  Try
    Result := False;
    if LockConnectionSkt(Socket) then
      Result := Socket.Connected;
  Except
    On E: Exception do
    Begin
      fIdTCPClientCon := nil;
      FConnection := nil;
      Result := False;
      ISIndyUtilsException(Self, E, 'GetActive')
    End;
  End;
end;

function TISIndyTCPClient.GetAddress: String;
begin
  if fServerAddress = '' then
    Result := inherited
  else
    Result := fServerAddress;
end;

function TISIndyTCPClient.GetIdleTimeOutFrmServer: integer;
Var
  SendData: ansistring;
  Rtn: TTCPTransactionTypes;
  KeyTxt, Response: ansistring;

begin
  Result := 0;
  if not CheckConnection then
    Exit;
  SendData := PackTransaction(SimpleRemoteAction(cIdleSecsOnServer + 'Seconds'),
    FRandomKey{$IFNDEF  SuppressIPMetering}
    , TimeStampMetering)
{$ELSE}
    )
{$ENDIF};
  SendTransaction(SendData, Rtn, KeyTxt, Response);
  if KeyTxt <> cSimpleRemoteAction then
    raise EExceptionIsComsNotExpected.Create('GetIdleTimeOutFrmServer KeyTxt:' +
      KeyTxt + '<>' + cSimpleRemoteAction);

  Result := StrToIntDef(Response, 0);
  if GlobalTCPLogAllData then
    ISIndyUtilsException(Self, '#' + ' Idle Timer Response = ' + Response);
end;

function TISIndyTCPClient.GetLinkStatus(ALocalPort, ALinkedLocalPort: integer;
  ALinkRef: ansistring; Var Aregistrations: ansistring): TLinkStates;
Var
  SendData, KeyTxt, Response: ansistring;
  Rtn: TTCPTransactionTypes;
  OffSet: integer;
  Tst: string;

begin
  Result := TLinkStates.CoupleError;
  if not CheckConnection then
    Exit;

  SendData := cIsLinkedOnServer + IntToStr(ALocalPort) + '#' +
    IntToStr(ALinkedLocalPort) + '#' + ALinkRef;
  SendData := PackTransaction(SimpleRemoteAction(SendData),
    FRandomKey{$IFNDEF  SuppressIPMetering}, TimeStampMetering)
{$ELSE} )
{$ENDIF};
  SendTransaction(SendData, Rtn, KeyTxt, Response);
  OffSet := Length(cIsLinkedOnServer);
  if (Length(Response) < OffSet + 3) or (Pos(cIsLinkedOnServer, Response) <> 1)
  then
    raise EExceptionIsComsNotExpected.Create('IsLinked  bad response =' +
      Response);

  Aregistrations := '';

  Tst := Response[OffSet + 1] + Response[OffSet + 2] + Response[OffSet + 3];

  Case Tst[1] of
    'C', 'c':
      Case Tst[2] of
        'A', 'a':
          Result := ThatPortCoupled;
        'B', 'b':
          Result := BothCoupled;
        'I', 'i':
          Result := ThisPortCoupled;
        'T', 't':
          Result := CoupledTogether;
        'O', 'o':
          Result := CoupleLinkOK;
      End;
    'N', 'n':
      Case Tst[2] of
        'A', 'a':
          Result := ThatPortExists;
        'I', 'i':
          Result := ThisPortExists;
      End;
    'R', 'r':
      Case Tst[2] of
        'O', 'o':
          Result := RegButNoLinks;
      End;
  End;
  if Tst[3] <> '#' then
    ISIndyUtilsException(Self, 'Tst[3]<>#  :: ' + Response)
  else
    Aregistrations := Copy(Response, (OffSet + 4), 255);
end;

function TISIndyTCPClient.IdTCPClientCon(AHost: String; APort: integer)
  : TIdTCPClient;
begin
  if fIdTCPClientCon = nil then
    try
      fIdTCPClientCon := TIsTrackIdTCPClientConnection.Create;
      // TIsTrackIdTCPClientConnection(fIdTCPClientCon).FLogMessage := AddLogMessage;
      fIdTCPClientCon.ReadTimeOut := cTCPClientReadTimeOut;
      fIdTCPClientCon.ConnectTimeout := 1000;
      fIdTCPClientCon.Connect(AHost, APort);
      if fIdTCPClientCon.Connected then
      Begin
        fIdTCPClientCon.ReadTimeOut := cTCPClientReadTimeOut;
        fIdTCPClientCon.ConnectTimeout := 1000 * 30;
        fIdTCPClientCon.OnDisconnected := FreeOldSocket;
      End
      Else
        FreeAndNil(fIdTCPClientCon);
      { Test
        FConnection.Intercept := TIdConnectionIntercept.Create(FConnection);
        FConnection.Intercept.OnSend := WhenSend;
        FConnection.Intercept.OnConnect := WhenConnected;
        FConnection.Intercept.OnReceive := WhenReceive;
        FConnection.Intercept.OnDisconnect := WhenDisConnected;
      }
    Except
      On E: Exception do
      Begin
        ISIndyUtilsException(Self, E, '#IdTCPClientCon Host=' + AHost);
        FreeAndNil(fIdTCPClientCon)
      End;
    end;
  FConnection := fIdTCPClientCon;

  if GlobalTCPLogAllData then
    ISIndyUtilsException(Self, '#' + 'New IdTCPClientCon >> Sessions=' +
      IntToStr(TIsTrackIdTCPClientConnection.CurrentConnections));

  Result := FConnection as TIdTCPClient;
end;

function TISIndyTCPClient.IsLinked: Boolean;
Var
  SendData, KeyTxt, Response: ansistring;
  Rtn: TTCPTransactionTypes;
  OffSet: integer;

begin
  Result := False;
  if not CheckConnection then
    Exit;

  SendData := cIsLinkedOnServer;
  SendData := PackTransaction(SimpleRemoteAction(SendData),
    FRandomKey{$IFNDEF  SuppressIPMetering}, TimeStampMetering)
{$ELSE} )
{$ENDIF};
  SendTransaction(SendData, Rtn, KeyTxt, Response);
  OffSet := Length(cIsLinkedOnServer);
  if (Length(Response) > OffSet) then
    Result := Pos(ansistring('CK#'), Response) = OffSet;
end;

function TISIndyTCPClient.LogTextOnServer(AData: ansistring): ansistring;
Var
  SendData: ansistring;
  Rtn: TTCPTransactionTypes;
  KeyTxt: ansistring;

begin
  Result := 'BooHoo';
  if not CheckConnection then
    Exit;
  SendData := PackTransaction(cLogOnServer + AData,
    FRandomKey{$IFNDEF  SuppressIPMetering}
    , TimeStampMetering)
{$ELSE}
    )
{$ENDIF};
  SendTransaction(SendData, Rtn, KeyTxt, Result);
  if KeyTxt <> cLogOnServer then
    raise EExceptionIsComsNotExpected.Create('KeyTxt:' + KeyTxt + '<>' +
      cLogOnServer);
  if GlobalTCPLogAllData then
    ISIndyUtilsException(Self, '#' + ' Log Data Response = ' + Result);
end;

function TISIndyTCPClient.MakeConnection: Boolean;
var
  SPt, ss, s, Key: ansistring;
  Rst: TTCPTransactionTypes;
  StartKeyCode { ,NewKey } : TDateTime;
{$IFDEF DEBUG}
{$IFDEF NEXTGEN}
  WS1, WS2: string;
{$ENDIF}
{$ENDIF}
begin
  Try
    FRandomKey := '';
    // ss := TRemoteDb.PersonalityAsTransactionData(Personality) +
    // TRemoteDb.FileNameAsTransactionData(FdbFileName);
{$IFDEF DEBUG}
{$IFDEF NEXTGEN}
    // WS2:=ss.Asstring;
{$ENDIF}
{$ENDIF}
{$IFDEF DEBUG}
    StartKeyCode := DebugStartKey;
{$ELSE}
    StartKeyCode := Now + 1.56577;
{$ENDIF}
    // TRemoteDb.RecoverStartupKey(ss, FPersonality, NewKey,s);
    ss := cApplicationHandshakeCode;
{$IFDEF DEBUG}
{$IFDEF NEXTGEN}
    WS2 := ss.AsString;
{$ENDIF}
{$ENDIF}
{$IFDEF FPC}
    uniquestring(ss);
{$ENDIF}
{$IFDEF NEXTGEN}
    Encrypt(ss.Length, pointer(ss), SizeOf(StartKeyCode), @StartKeyCode);
{$ELSE}
    Encrypt(Length(ss), @ss[1], SizeOf(StartKeyCode), @StartKeyCode);
{$ENDIF}
    SPt := cStartConnection + ss;
{$IFDEF DEBUG}
{$IFDEF NEXTGEN}
    WS2 := ss.AsString;
    WS1 := SPt.AsString;
{$ENDIF}
{$ENDIF}
    SPt := PackTransaction(SPt, ''{$IFNDEF  SuppressIPMetering},
      TimeStampMetering)
{$ELSE}
      )
{$ENDIF};
{$IFDEF DEBUG}
{$IFDEF NEXTGEN}
    WS2 := SPt.AsString;
{$ENDIF}
{$ENDIF}
    SendTransaction(SPt, Rst, Key, s);
    Result := Key = cStartConnection;
    if s = '' then
      raise EExceptionIsComsNotExpected.Create('No Response From ' + fPeerIP);
{$IFDEF DEBUG}
{$IFDEF NEXTGEN}
    WS2 := s.AsString;
{$ENDIF}
{$ENDIF}
    if Rst = NewCon then
    Begin
      ss := s;
      uniquestring(s);
{$IFDEF NEXTGEN}
      Encrypt(s.Length, pointer(s), SizeOf(StartKeyCode), @StartKeyCode);
{$ELSE}
      Encrypt(Length(s), @s[1], SizeOf(StartKeyCode), @StartKeyCode);
{$ENDIF}
{$IFDEF DEBUG}
{$IFDEF NEXTGEN}
      WS2 := s.AsString;
{$ENDIF}
{$ENDIF}
    End;
    if Rst <> NewCon then
      raise EExceptionIsComsNotExpected.Create(s);

    FNotAuthorized := False;
{$IFDEF NEXTGEN}
    case Char(s[0]) of
{$ELSE}
    case s[1] of
{$ENDIF}
      'E':
        FEncrypted := true;
      'U':
        FNotAuthorized := true;
      'D':
        FEncrypted := False;
    else
      Begin
        // IfDef ForceBadConnectionString
        s := ss;
        StartKeyCode := 1.676669;
        // From TISIndyTCPSvrSession.AcceptStart.TestConnectionData
        uniquestring(s);
{$IFDEF NEXTGEN}
        Encrypt(s.Length, pointer(s), SizeOf(StartKeyCode), @StartKeyCode);
{$ELSE}
        Encrypt(Length(s), @s[1], SizeOf(StartKeyCode), @StartKeyCode);
{$ENDIF}
        if s[1] = 'U' then
          s := 'Bad Server Application Handshake Code ::' +
            cApplicationHandshakeCode
        else
          s := s + '   Enc:' + FormatDateTime('dd mm yy', StartKeyCode);
        ISIndyUtilsException(Self, '#' + s);
        Raise Exception.Create(s);
      End;
    end; // case

    if not FNotAuthorized then
{$IFDEF NEXTGEN}
      case Char(s[1]) of
{$ELSE}
      case s[2] of
{$ENDIF}
        'F':
          FSecAuthStatus := true;
        'S':
          FSecAuthStatus := False;
      else
        raise EExceptionIsComsNotExpected.Create('Bad Index Response::' + s)
      end;
    // case
{$IFDEF NEXTGEN}
    if s.Length > 2 then
      FRandomKey := Copy(s, 3, s.Length);
    { First letter =1 }
{$ELSE}
    if Length(s) > 2 then
      FRandomKey := Copy(s, 3, Length(s));
{$ENDIF}
    if Result And Assigned(fDoAfterConnection) then
      fDoAfterConnection(Self);
  Except
    On E: Exception do
    Begin
      raise EExceptionIsComsNotExpected.Create('Make Connection::' + E.Message);
    End;
  end;
end;

function TISIndyTCPClient.PollDue: Boolean;
Var
  ObjTime: TTimeSpan;
begin
  ObjTime := FChnlStopWatch.Elapsed;
  Result := FNextPoll < ObjTime;
end;

function TISIndyTCPClient.PortId: String;
begin
  Try
    Result := 'Local Port:' + IntToStr(LocalPort);
  Except
    On E: Exception do
    begin
      Result := 'TextID Exception';
      ISIndyUtilsException(Self, E, 'TISIndyTCPClient.TextID  ' + Result);
    end;
  End;
end;

function TISIndyTCPClient.PutLargeStreamToServer(AStream: Tstream;
  const AServerFileName: ansistring): Boolean;
var
  Rtn, Key, Trans: ansistring;
  Sz, NxtBlock: Int64;
  BlockSz, DataSize: Int32;
  DataSent: integer;
  TrnsType: TTCPTransactionTypes;
  NxtData: ansistring;
  // Buffer:PAnsiChar;
begin
  NxtBlock := 0;
  Result := False;
  try
    if AServerFileName = '' then
      Exit;
    if AStream = nil then
      Exit;
    CheckConnection;
    Sz := AStream.Seek(0, soEnd);
    AStream.Seek(0, soFromBeginning);

    BlockSz := cMaxDataChunk;
    DataSize := BlockSz;
    NxtBlock := 0;

{$IFDEF NEXTGEN}
    NxtData.Length := BlockSz;
{$ELSE}
    SetLength(NxtData, BlockSz);
{$ENDIF}
    while NxtBlock < Sz do
    begin
      if DataSize > Sz - NxtBlock then
      Begin
        DataSize := Sz - NxtBlock;
{$IFDEF NEXTGEN}
        NxtData.Length := DataSize;
{$ELSE}
        SetLength(NxtData, DataSize);
{$ENDIF}
      End;
{$IFDEF NEXTGEN}
      NxtData.ReadBytesFrmStrm(AStream, DataSize);
{$ELSE}
      SetLength(NxtData, DataSize);
      AStream.Read(NxtData[1], DataSize);
{$ENDIF}
      Trans := PackTransaction(PutBlockToServerFileTransaction(AServerFileName,
        NxtData, NxtBlock), FRandomKey{$IFNDEF  SuppressIPMetering},
        TimeStampMetering)
{$ELSE}
        )
{$ENDIF};
      SendTransaction(Trans, TrnsType, Key, Rtn);
      // DataSize := Length(Rtn);
      DataSent := StrToIntDef(Rtn, 0);
      if DataSent <> DataSize then
        raise Exception.Create('DataSent{' + IntToStr(DataSent) +
          '} <> DataSize{' + IntToStr(DataSize) + '}');
      NxtBlock := NxtBlock + DataSent;
    end;
    Result := true;
  Except
    On E: Exception do
      ISIndyUtilsException(Self, E, 'PutLargeStreamToServer >>' +
        AServerFileName + ' Next Block ::' + IntToStr(NxtBlock));
  end;
end;

function TISIndyTCPClient.Reconnect(const ACurrentTransanction
  : ansistring): Boolean;
var
  ActiveDataSz, ActiveDataStart: integer;
begin
  Result := False;
  if GblIndyComsInFinalize then
    Exit;

  if fInReconnect then
  Begin
    ISIndyUtilsException(Self, 'Rentering Reconnect ::' + TextID);
    Exit;
  End;
  If FDoNotTryAgainUntil > Now Then
    Exit;
  try
    fInReconnect := true;
    FDoNotTryAgainUntil := 0.0;
    if Active then
      CloseConnection;
    try
      { Encrypt(Length(s) - 3, @s[4], Length(AEncryptKey), @AEncryptKey[1]);
        Result := CTransactionStart + Txn.a + Txn.b + Txn.c + Txn.d + s + CTransactionEnd; }
      try
{$IFDEF NEXTGEN}
        ActiveDataSz := ACurrentTransanction.Length;
        ActiveDataSz := ActiveDataSz - 3 - 4 - 1 - 1;
        // ActiveDataSz := Length(ACurrentTransanction) - 3 -
        // Length(CTransactionStart) - 4 - Length(CTransactionEnd);
        ActiveDataStart := 4 + 1 + 4;
        // ActiveDataStart := 4 + Length(CTransactionStart) + 4;
        if (ActiveDataSz > 0) and (FRandomKey <> '') then
          Encrypt(ActiveDataSz, pointer(Int64(pointer(ACurrentTransanction)) +
            ActiveDataStart - 1), Length(FRandomKey), pointer(FRandomKey));
{$ELSE}
        ActiveDataSz := Length(ACurrentTransanction) - 3 -
          Length(CTransactionStart) - 4 - Length(CTransactionEnd);
        ActiveDataStart := 4 + Length(CTransactionStart) + 4;
        if (ActiveDataSz > 0) and (FRandomKey <> '') then
          Encrypt(ActiveDataSz, @ACurrentTransanction[ActiveDataStart],
            Length(FRandomKey), @FRandomKey[1]);
{$ENDIF}
      Except
        On E: Exception do
        Begin
          FDoNotTryAgainUntil := Now + c30SecondsDateTime;
          ISIndyUtilsException(Self, E, ' Getting new Key:' + TextID);
          Exit;
        End;
      end;
      try
        if not Active then
          Result := Activate
        else
          Result := true;
      Except
        On E: Exception do
        Begin
          FDoNotTryAgainUntil := Now + c30SecondsDateTime;
          ISIndyUtilsException(Self, E, ' Activate new Key:' + TextID);
          Exit;
        End;
      end;

      if Not Result then
        FDoNotTryAgainUntil := Now + c30SecondsDateTime
      else
        Try
          MakeConnection;
          if (ActiveDataSz > 0) and (FRandomKey <> '') then
{$IFDEF NEXTGEN}
            Encrypt(ActiveDataSz, pointer(Int64(pointer(ACurrentTransanction)) +
              ActiveDataStart - 1), FRandomKey.Length, pointer(FRandomKey));
{$ELSE}
            Encrypt(ActiveDataSz, @ACurrentTransanction[ActiveDataStart],
              Length(FRandomKey), @FRandomKey[1]);
{$ENDIF}
        Except
          On E: Exception do
          begin
            FDoNotTryAgainUntil := Now + c30SecondsDateTime;
            ISIndyUtilsException(Self, E, '# Decoding Key::');
            Exit;
          end;
        end;
    finally
      fInReconnect := False;
    end;
  except
    on E: Exception do
    Begin
      FDoNotTryAgainUntil := Now + c30SecondsDateTime;
      ISIndyUtilsException(Self, E, '#FDoNotTryAgainUntil ' +
        FormatDateTime('nn:ss.zzz', FDoNotTryAgainUntil));
      WasClosedForcfullyOrGracefully;
      // raise EExceptionIsComsNotExpected.Create('Reconnect Error::' + E.Message);
    End;
  end;
end;

function TISIndyTCPClient.RestartCommsServer: String;
var
  Rtn, Key, Trans: ansistring;
  TrnsType: TTCPTransactionTypes;
begin
  If not CheckConnection then
  Begin
    Result := 'Status: No Server Connection' + CRLF + 'To Address:' +
      fServerAddress + ' Port:' + IntToStr(fServerPort);;
    Exit;
  End;

  Trans := PackTransaction(SimpleRemoteAction(cRemoteResetServer),
    FRandomKey{$IFNDEF  SuppressIPMetering}, TimeStampMetering)
{$ELSE}
    )
{$ENDIF};
  SendTransaction(Trans, TrnsType, Key, Rtn);
  Result := Rtn;
end;

procedure TISIndyTCPClient.SendTransaction(AData: ansistring;
  out ATrnctType: TTCPTransactionTypes; out AKey, ANewData: ansistring);
begin
  try
    if not Active then
      if not fInReconnect then
        if not Reconnect(AData) then
          Exit;
    inherited;
    // On full Duplex Session Wait until readThread Releases
  Except
    On E: Exception do
    Begin
      ISIndyUtilsException(Self, E,
        '#SendTransaction - Send Remote Transaction');
      if fInReconnect then
        raise EExceptionIsComsNotExpected.Create
          ('#SendTransaction - ReEntry in Reconnect::' + E.Message);
    End;
  end;
end;

function TISIndyTCPClient.ServerConnections(AResults: TStrings;
  ARegThisValue: ansistring): Boolean;
var
  Rtn, Key, Trans: ansistring;
  Rtns: String;
  TrnsType: TTCPTransactionTypes;
begin
  Result := False;
  If not CheckConnection then
    Exit;

  Trans := PackTransaction(SimpleRemoteAction(cRemoteServerConnections +
    ARegThisValue), FRandomKey{$IFNDEF  SuppressIPMetering}, TimeStampMetering)
{$ELSE}
    )
{$ENDIF};
  SendTransaction(Trans, TrnsType, Key, Rtn);
  Rtns := Rtn;
  // make it string
  if Rtns <> '' then
    if Pos('|', Rtns) > 1 then
      try
        if AResults <> nil then
        begin
          AResults.Text := Rtns;
          if AResults.Count > 0 then
            Result := true;
        end
        Else
          Result := true;
      Except
        Result := False;
      end
    Else
      Result := False;

  if not Result then
    if AResults <> nil then
      AResults.Text := Rtns;
end;

function TISIndyTCPClient.ServerDetails: ansistring;
var
  Rtn, Key, Trans: ansistring;
  TrnsType: TTCPTransactionTypes;
begin
  If not CheckConnection then
  Begin
    Result := 'Status: No Server Connection' + CRLF + 'To Address:' +
      fServerAddress + ' Port:' + IntToStr(fServerPort);;
    Exit;
  End;

  Trans := PackTransaction(SimpleRemoteAction(cRemoteServerDetails),
    FRandomKey{$IFNDEF  SuppressIPMetering}, TimeStampMetering)
{$ELSE}
    )
{$ENDIF};
  SendTransaction(Trans, TrnsType, Key, Rtn);
  Result := Rtn;
end;

function TISIndyTCPClient.ServerFilesAvailable(ADirName: ansistring)
  : ansistring;
var
  Rtn, Key, Trans: ansistring;
  TrnsType: TTCPTransactionTypes;
begin
  Trans := PackTransaction(SimpleRemoteAction(cRemoteListAvailableFiles + '^' +
    ADirName), FRandomKey{$IFNDEF  SuppressIPMetering}, TimeStampMetering)
{$ELSE}
    )
{$ENDIF};
  SendTransaction(Trans, TrnsType, Key, Rtn);
  Result := Rtn;
end;

function TISIndyTCPClient.ServerSetRefConnection(AReferenceValue
  : ansistring): Boolean;
// Add  AReferenceValue checks AReferenceValue exists on server
// Similar to
// function TISIndyTCPClient.ServerConnections(nil, ARegThisValue: ansistring)
// But result checks AReferenceValue exists
var
  Rtn, Key, Trans: ansistring;
  Command: ansistring;
  TrnsType: TTCPTransactionTypes;
  Rslt: integer;
begin
  Try
    Result := False;
    If not CheckConnection then
      Exit;
    if AReferenceValue = '' then
      Exit;

    Command := cRemoteServerConnections + AReferenceValue;

    Trans := PackTransaction(SimpleRemoteAction(Command),
      FRandomKey{$IFNDEF  SuppressIPMetering}, TimeStampMetering)
{$ELSE}
      )
{$ENDIF};
    SendTransaction(Trans, TrnsType, Key, Rtn);
    if Rtn <> '' then
      Rslt := Pos(AReferenceValue, Rtn)
    else
      Rslt := -1;
    Result := Rslt > 0;
    if Result then
      if Self is TISIndyTCPFullDuplexClient then
        SetFullDuplex(true);
  Except
    On E: Exception do
    begin
      ISIndyUtilsException(Self, E, 'ServerSetRefConnection');
      Result := False;
    end;
  End;
end;

procedure TISIndyTCPClient.SetActive(const Value: Boolean);
begin
  if Value then
  Begin
    Activate;
  End
  Else
    CloseConnection;
end;

procedure TISIndyTCPClient.SetAddress(const Value: String);
begin
  if Active then
    CloseConnection;
  fServerAddress := Value;
  fPeerIP := Value;
  fCreatedViaStartAccess := False;
  FDoNotTryAgainUntil := 0.0;
end;

procedure TISIndyTCPClient.SetPermHold(const Value: Boolean);
begin
  FPermHold := Value;
  if FPermHold then
    TstServerPoll;
end;

procedure TISIndyTCPClient.SetPort(const Value: TIdPort);
begin
  if Active then
    CloseConnection;
  fServerPort := Value;
  fPeerPort := Value;
  fCreatedViaStartAccess := False;
  FDoNotTryAgainUntil := 0.0;
end;

{$IFNDEF  SuppressIPMetering}

procedure TISIndyTCPClient.SetTimeStampMetering(const Value: Boolean);
begin
  FTimeStampMetering := Value;
end;
{$ENDIF}

function TISIndyTCPClient.SimpleActionExtTransaction(ACommand: ansistring)
  : ansistring;
Var
  SendData: ansistring;
  Rtn: TTCPTransactionTypes;
  KeyTxt: ansistring;

begin
  if not CheckConnection then
  Begin
    Result := '';
    Exit;
  End;

  Result := 'BooHoo';
  SendData := PackTransaction(ACommand, FRandomKey{$IFNDEF  SuppressIPMetering},
    TimeStampMetering)
{$ELSE}
    )
{$ENDIF};
  SendTransaction(SendData, Rtn, KeyTxt, Result);
  if KeyTxt <> cSimpleRemoteAction then
  Begin
    Result := 'Error ' + KeyTxt + '<>' + cSimpleRemoteAction + ' Data='
      + Result;
    if GLogISIndyUtilsException then
      ISIndyUtilsException(Self, Result);
  End;
end;

constructor TISIndyTCPClient.StartAccess(const AServerName: String;
  APort: integer; ADoAfterConnection: TISIndyTCPEvent = nil);
var
  ErrorStr: ansistring;
  ObjTime: TTimeSpan;
begin
  ErrorStr := '';
  fCreatedViaStartAccess := true;
  Create;
  FPoleInterval := TTimeSpan.FromSeconds(90);
  FChnlStopWatch.StartNew;
  ObjTime := FChnlStopWatch.Elapsed;
  Try
    FNextPoll := ObjTime.Add(FPoleInterval);
    fServerAddress := AServerName;
    fServerPort := APort;
    fDoAfterConnection := ADoAfterConnection;

    If (fIdTCPClientCon <> nil) then
    Begin
      ISIndyUtilsException(Self,
        'Startaccess Existing socket<>nil should not happen ' + AServerName +
        ':' + IntToStr(APort));
      If fIdTCPClientCon.Connected then
        fIdTCPClientCon.OnDisconnected := FreeOldSocket
      Else
        WasClosedForcfullyOrGracefully;
    End;

    fIdTCPClientCon := nil;
    If Reconnect('') Then
    Begin
      If (fIdTCPClientCon <> nil) then
        fIdTCPClientCon.OnDisconnected := FreeOldSocket;
    End
    else
    Begin
      ErrorStr := 'Failed to connect to ' + AServerName + ':' + IntToStr(APort);
      ISIndyUtilsException(Self, '#' + 'Set Access ' + ErrorStr);
    End;
    // if Assigned(AOnLogMessage) then
    // OnLogMsg := AOnLogMessage;

    if GblLogAllChlOpenClose then
      ISIndyUtilsException(Self, '#' + 'Set Access ' + TextID + ErrorStr);
  Except
    on E: Exception do
    Begin
      ErrorStr := 'Exception on connect to ' + AServerName + ':' +
        IntToStr(APort);
      ISIndyUtilsException(Self, E, 'TISIndyTCPClient.StartAccess :: ' + TextID
        + #13#10 + ErrorStr);
    End;
  End;
end;

function TISIndyTCPClient.StringTransaction(aString: String): String;
Var
  TrnsType: TTCPTransactionTypes;
  Key, Rtn: ansistring;
begin
  SendTransaction(PackString(aString, FRandomKey{$IFNDEF  SuppressIPMetering},
    TimeStampMetering)
{$ELSE}
    )
{$ENDIF}, TrnsType, Key, Rtn);
  Case TrnsType of
    MvString:
      Result := RecoverTrnsString(Rtn);
    FlgError:
      Result := 'Error::' + Rtn;
  Else
    Result := 'Error Key=' + Key + ' Message::' + Rtn;
  End;
end;

function TISIndyTCPClient.TextID: String;
begin
  Try
    Result := 'Clt Prt:' + IntToStr(LocalPort) + ' To ' + Address + ':' +
      IntToStr(Port);
  Except
    On E: Exception do
    begin
      Result := 'TextID Exception';
      ISIndyUtilsException(Self, E, '#TISIndyTCPClient.TextID  ' + Result);
    end;
  End;
end;

procedure TISIndyTCPClient.TstServerPoll;
Var
  ServerIdle: TTimeSpan;
  Seconds: integer;
begin
  Try
    Seconds := GetIdleTimeOutFrmServer;
    if Seconds < 1 then
      Seconds := 180;
    If Seconds < FPoleInterval.TotalSeconds * 3 then
      FPoleInterval := TTimeSpan.FromSeconds(Seconds div 3);
    ServerIdle := TTimeSpan.FromSeconds(Seconds);
  Except
    FPoleInterval := TTimeSpan.FromMinutes(1); // one minute
  End;
end;

procedure TISIndyTCPClient.WasClosedForcfullyOrGracefully;
begin
  Try
    if LockConnection then
      Try
        Try
          FConnection := nil;
          if fIdTCPClientCon <> nil then
            FreeAndNil(fIdTCPClientCon);
        Except
          On E: Exception do
          begin
            ISIndyUtilsException(Self, E,
              'TISIndyTCPClient.WasClosedForcfullyOrGracefully::' + TextID);
            ApplicationFlagThreadMsg('WasClosedForcfullyOrGracefully ' +
              E.Message);
            fIdTCPClientCon := nil;
          end;
        End;
        FConnection := nil;
      Finally
        LockConnectionFree;
      End;
  Finally
    inherited;
  End;
end;

function TISIndyTCPClient.Write(AData: RawByteString): integer;
Var
  ObjTime: TTimeSpan;
begin
  ObjTime := FChnlStopWatch.Elapsed;
  Try
    FNextPoll := ObjTime + FPoleInterval;
    Result := inherited;
  Except
    On E: Exception do
    begin
      FNextPoll := ObjTime + FPoleInterval;
      Result := 0;
      ISIndyUtilsException(ClassName + ' Write', E.Message);
    end;
  End;
end;

{ Test
  procedure TISIndyTCPClient.WhenConnected(ASender: TIdConnectionIntercept);
  Var
  s: PAnsiChar;
  begin
  s := 'ggggg';
  end;

  procedure TISIndyTCPClient.WhenDisConnected(ASender: TIdConnectionIntercept);
  Var
  s: PAnsiChar;
  begin
  s := 'ggggg';
  end;

  procedure TISIndyTCPClient.WhenReceive(ASender: TIdConnectionIntercept;
  var ABuffer: TIdBytes);
  Var
  s: AnsiString;
  begin
  s := BytesToAnsiStringIS(ABuffer);
  end;

  procedure TISIndyTCPClient.WhenSend(ASender: TIdConnectionIntercept;
  var ABuffer: TIdBytes);
  Var
  s: AnsiString;
  begin
  s := BytesToAnsiStringIS(ABuffer);
  end;
  { }

{ FISIndyTCPBase }

// procedure TISIndyTCPBase.AddFullDuplexLogMessage(TextID, AMsg: String);
// begin
// try
// if fFullDuplex then
// Begin
// If FLoggingListLock.TryEnter then
// Try
// If FFullDupLogList = nil then
// FFullDupLogList := TStringlist.Create;
// If FFullDupLogList.Count < 100 then
// FFullDupLogList.Add(TextID + FormatDateTime(' : ddd hh:nn:ss : ',
// Now) + AMsg)
// Finally
// FLoggingListLock.Release;
// End
// Else
// Inc(FLogsMissed);
// end;
// Except
// end;
// end;

// procedure TISIndyTCPBase.AddLogMessage(ATextID, AMsg: String);
// begin
// Try
// If FLoggingListLock.TryEnter then
// try
// If FLogList = nil then
// FLogList := TStringlist.Create;
// If FLogList.Count < 100 then
// FLogList.Add(ATextID + FormatDateTime(' : ddd hh:nn:ss : ',
// Now) + AMsg)
// finally
// FLoggingListLock.Release;
// end
// else
// Inc(FLogsMissed);
// Except
// on E: Exception do
// ISIndyUtilsException(Self, E, '# AddLogMessage')
// end;
// end;

procedure TISIndyTCPBase.ApplicationProcessMessages;
begin
  Try
    if (TThread.CurrentThread.ThreadID = MainThreadID) then
      if Assigned(GlobalApplicationProcessMessages) then
        GlobalApplicationProcessMessages;
  Except
    On E: Exception do
      ApplicationFlagThreadMsg(Self, E,
        'TISIndyTCPBase.ApplicationProcessMessages');
  End;
end;

function TISIndyTCPBase.BindingIsLocal(ABind: TIdSocketHandle): Boolean;
Var
  Ip1, IP2, ss: String;
  EndCh, StartCh: PChar;
Const
  Dot: Char = '.';
begin
  Result := False;
  if ABind = nil then
    Exit;
  if ABind.PeerIP = '127.0.0.1' then
    Result := true
  else
  begin
    Ip1 := ABind.IP;
    IP2 := ABind.PeerIP;
    if (Ip1 <> '') and (IP2 <> '') then
    begin
      StartCh := PChar(Ip1);
      EndCh := StrRScan(StartCh, Dot);
      if EndCh <> nil then
      begin
        ss := Copy(Ip1, 1, (EndCh - StartCh));
        Result := Pos(ss, IP2) = 1;
      end;
    end;
  end;
end;

function TISIndyTCPBase.BytesToLogText(const AData: array of Byte): String;
// put byte data as one to three lines in log msg
begin
  Result := #13#10 + BytesToTextString(AData, 50);
end;

function TISIndyTCPBase.BytesToLogText(const AData: ansistring): String;
// put byte data as one to three lines in log msg
begin
  Result := #13#10 + BytesToTextString(AData, 50);
end;

function TISIndyTCPBase.CallOnLocalSubNet: Boolean;
Var
  Socket: TIdIOHandlerSocket;
begin
  Result := False;
  if LockConnectionSkt(Socket) then
    Result := BindingIsLocal(Socket.Binding)
end;

function TISIndyTCPBase.CheckConnection: Boolean;
Var
  Socket: TIdIOHandlerSocket;
begin
  Result := False;
  if LockConnectionSkt(Socket) then
    Result := Socket.Connected;
end;

function TISIndyTCPBase.CheckOutputData(AData: ansistring): ansistring;
// Confirms Format of a Transaction Packet
Var
  DataLen: integer;
begin
  Result := '';
  DataLen := Length(AData);
  if DataLen < 9 then
  begin
    Result := 'Transaction too small::' + AData;
    Exit;
  end;
  if AData[1] <> '<' then
  begin
    Result := 'Bad Start ::' + Copy(AData, 1, 10);
    Exit;
  end;
  if AData[DataLen] <> '>' then
  begin
    Result := 'Bad End ::' + Copy(AData, 1, 10) + '.........' +
      Copy(AData, DataLen - 8, 10);
    Exit;
  end;
end;

function TISIndyTCPBase.CheckReadBusy: Boolean;
Var
  TM: TTimeSpan;
begin
  Result := False;
  Dec(FDecReadCount);
  if FDecReadCount < 0 then
  begin
    TM := FChnlStopWatch.Elapsed;
    FDecReadCount := CVLrgeBusy;
    if FNextReadBusyDate > TM then
      Result := true;
    FNextReadBusyDate := TM.Add(TTimeSpan.FromHours(1));
    if Result then
      ISIndyUtilsException(Self, '#CheckReadBusy True Read more than ' +
        IntToStr(CVLrgeBusy) + ' per hour ' + TextID);
  end;
end;

function TISIndyTCPBase.CheckWriteBusy: Boolean;
Var
  TM: TTimeSpan;
begin
  Result := False;
  Dec(FDecWriteCount);
  if FDecWriteCount < 0 then
  begin
    TM := FChnlStopWatch.Elapsed;
    FDecWriteCount := CVLrgeBusy; // Send Transactions Per Hour
    if FNextWriteBusyDate > TM then
      Result := true;
    FNextWriteBusyDate := TM.Add(TTimeSpan.FromHours(1));
  end;
  if Result then
    ISIndyUtilsException(Self, '#CheckWriteBusy True Write more than ' +
      IntToStr(CVLrgeBusy) + ' per hour ' + PortId);
end;

procedure TISIndyTCPBase.CloseConnection;
Var
  Socket: TIdIOHandlerSocket;
begin
  ApplicationFlagThreadMsg('TISIndyTCPBase.CloseConnection');
  if LockConnectionSkt(Socket) then
  Begin
    if Socket.Connected then
      Socket.Close; // Gracefully;
  end;

  if LockConnectionSkt(Socket) then
    FreeAndNil(FConnection);

  if GblLogAllChlOpenClose then
    ISIndyUtilsException(Self, '#TISIndyTCPBase.Close Connection ::' + TextID);
end;

function TISIndyTCPBase.CloseIsObjGracefully: Boolean;
begin
  ApplicationFlagThreadMsg('TISIndyTCPBase.CloseIsObjGracefully ' + TextID);
  Result := False;
  Try
    Try
      CloseConnection;
      SetConnection(nil);
      Result := true;
    Except
      On E: Exception do
        ISIndyUtilsException(Self, E, 'TISIndyTCPBase.CloseIsObjGracefully');
    end;
    WasClosedForcfullyOrGracefully;
  Except
    On E: Exception do
    begin
      FConnection := nil;
      ISIndyUtilsException(Self, E, '#TISIndyTCPBase.CloseIsObjGracefully');
    end;
  End;
End;

constructor TISIndyTCPBase.Create;
begin
  Try
    FTotalSessionRead := 0;
    FChnlStopWatch := TStopWatch.StartNew;
    if FChnlStopWatch.IsHighResolution then
      // FChnlStopWatch.Start
    else
      ISIndyUtilsException(Self, 'Not FChnlStopWatch.IsHighResolution');
    FLastFullDplxIncoming := FChnlStopWatch.Elapsed;
    FClosingTcpSocket := False;
    if Not FConnectionCounted then
    Begin
      Inc(GCountOfConnections);
      Inc(GCountOfHistoricalCons);
      FConnectionCounted := true;
      if Assigned(GlobalCountOfComsObjectTypes) then
        GlobalCountOfComsObjectTypes.CountComsTypes(Self, true);
      // FLoggingListLock := TCriticalSection.Create;
    End;
    FDecWriteCount := CVLrgeBusy;
    FDecReadCount := CVLrgeBusy;
  Except
    On E: Exception do
      ISIndyUtilsException(Self, E, 'TISIndyTCPBase Create');
  End;
  Inherited;
  TSingletonObjTimeSpanRecording.RecordObjectOnCreate(Self);
end;

procedure TISIndyTCPBase.DecodeIndyTCPBaseTransStart(const ABuffer
  : array of Byte; ACharsRead: integer; out ATransactionSize: Longword;
  out AKey, ANewData: ansistring);
// Transaction Format
// size
// Key
// S       Data>>>>>>>>>>>>>>>>>>>>>>>>>Transaction Sz>>>>>>>>>>>>>>>>>T
// <1234KEYADATAADATAADATAADATAADATAADATAADATAADATAADATAADATAADATAADATA>
// ^                        Transaction Size                   ^
{ Sub } Function FormatInvalid(ASz: integer; ABadStart: Boolean): ansistring;
  Var
    TxtBuffer: TIdBytes;
    i: integer;

  Begin
    TxtBuffer := nil;
    i := Length(ABuffer);
    if i > 8 then
      i := 8;
    SetLength(TxtBuffer, i);
    for i := 0 to Length(TxtBuffer) - 1 do
      TxtBuffer[i] := ABuffer[i];

    if ASz < MinTransactionSz then
      Result := IntToStr(ASz) + '<Min Sz  '
    else if ASz > CMaxDuplexPacket then
      Result := IntToStr(ASz) + '>Max Sz  '
    Else
      Result := 'Size =' + IntToStr(ASz) + '   ';

    Result := '  Total Pos = ' + IntToStr(FTotalSessionRead) + '  ' + Result;

    if ABadStart then
      Result := Result + 'Bad Start ::'#13#10 + BytesToTextString(TxtBuffer,
        15) + #13#10
    Else
      Result := Result + '   Header ::'#13#10 + BytesToTextString(TxtBuffer,
        30) + #13#10;
  End;

var
  i: integer;
  ss: String;

begin
  try
    AKey := '';
    ANewData := '';
    ATransactionSize := 0;
    // If (Abuffer = nil) then
    // Exit;
    if Length(ABuffer) < 1 then
      Exit;

    if (ACharsRead < MinTransactionSz) or (ABuffer[0] <> Ord(CTransactionStart))
    then
    begin
      ss := '#DecodeTransactionStart ' + TextID + FormatInvalid(ACharsRead,
        (ABuffer[0] <> Ord(CTransactionStart)));
      ISIndyUtilsException(Self, ss);

      raise EExceptionIsComsBadStart.Create('#DecodeTransactionStart');
      // recover transaction from call location
    end;

    ATransactionSize := ABuffer[1] + ABuffer[2] * 256 + ABuffer[3] * 256 * 256 +
      ABuffer[4] * 256 * 256 * 256;

    if ATransactionSize > CMaxDuplexPacket then
    Begin
      ss := 'Decode#TransStart ' + TextID +
        FormatInvalid(ATransactionSize, False);
      ISIndyUtilsException(Self, ss);
      Raise EExceptionIsComsBadStart.Create('CMaxDuplexPacket Exceeded::')
      // recover transaction from call location
    End;

    i := ACharsRead - 8;
    if i < 0 then
      i := 0;
    // Short transactions (Got) have no data
    // So Transaction size is 0
    // Old code returns a > because AChars read=9
    // but new code Chars read = 8
    if i > ATransactionSize + 1 then
      i := ATransactionSize + 1;
    AKey := AnsiChar(ABuffer[5]) + AnsiChar(ABuffer[6]) + AnsiChar(ABuffer[7]);
    if Length(ABuffer) < (i + MinTransactionSz) then
    Begin
      ANewData := '';
      Exit;
    End;

{$IFDEF NEXTGEN}
    ANewData.CopyBytesFromMemory(@ABuffer[8], i);
{$ELSE}
    SetLength(ANewData, i);
    if i > 0 then
      CopyMemory(@ANewData[1], @ABuffer[8], i);
{$ENDIF}
  except
    On EExceptionIsComsBadStart do
      Raise;
    on E: Exception do
    Begin
      ISIndyUtilsException(Self, E, 'Decode#IndyTCPBaseTransactionStart '
        + TextID);
      raise EExceptionIsComsBadStart.Create
        ('DecodeIndyTCPBaseTransactionStart::' + E.Message);
    End;
  end;
end;

function TISIndyTCPBase.DecodeSafeFileTransferPath(ACmdPlusPath: string)
  : ansistring;
var
  i: integer;
  UnixPath: Boolean;

begin
  Result := '';
  if FFileAccessBasePath = '' then
    Exit;

  Result := ACmdPlusPath;

  i := Pos('^', ACmdPlusPath);
  if i > 0 then
    Result := Copy(ACmdPlusPath, i + 1, Length(ACmdPlusPath));

  UnixPath := TPath.DirectorySeparatorChar = '/';

  if UnixPath then
    Result := StringReplace(Result, '\', '/', [rfReplaceAll])
  else
    Result := StringReplace(Result, '/', '\', [rfReplaceAll]);

  if Pos(ansistring(Lowercase(FFileAccessBasePath)), Lowercase(Result)) = 1 then
    Exit // c:full file name
  else if UnixPath then
  begin
    if (Pos('/mnt/', ACmdPlusPath) > 0) or (Pos('/MNT/', ACmdPlusPath) > 0) or
      (Pos('..', ACmdPlusPath) > 0) or (Pos('./', ACmdPlusPath) > 0)
    { or ?????? (Pos('/', ACmdPlusPath) > 0) }
    then
      raise EExceptionIsComsNotExpected.Create('Illegal Command File Name ::' +
        ACmdPlusPath);
  end
  else if (Pos(':', ACmdPlusPath) > 0) or (Pos('\\', ACmdPlusPath) > 0) or
    (Pos('..', ACmdPlusPath) > 0) or (Pos('>\', ACmdPlusPath) > 0)
  { or ?????? (Pos('/', ACmdPlusPath) > 0) }
  then
    raise EExceptionIsComsNotExpected.Create('Illegal Command File Name ::' +
      ACmdPlusPath);

  if Result = '' then
    Result := FFileAccessBasePath
  else
    Result := TPath.Combine(FFileAccessBasePath, Result); { }
end;

procedure TISIndyTCPBase.DecWaitAndProcess;
begin
  Dec(FReadWaitCount);
  if FReadWaitCount > 0 then
    if FReadInMainThread then
      ApplicationProcessMessages;
end;

destructor TISIndyTCPBase.Destroy;
Var
  LOnDestroy: TISIndyTCPEvent;
  Msg: String;
  LoggingListCount: integer;
begin
  FClosingTcpSocket := true;
  LoggingListCount := 50;
  if GblLogAllChlOpenClose then
    ISIndyUtilsException(Self, '#' + 'Enter TISIndyTCPBase Destroy >>' + TextID
      + #13#10'Object Duration ' + FChnlStopWatch.Elapsed.ToString +
      #13#10'Thread =' + IntToStr(TThread.CurrentThread.ThreadID));
  try
    TSingletonObjTimeSpanRecording.RecordObjectLifeTimeOnDestroy(Self,
      FChnlStopWatch.Elapsed);
    try
      LOnDestroy := FOnDestroy;
      FOnDestroy := nil;
      If Assigned(LOnDestroy) then
        try
          LOnDestroy(Self);
        Except
          On E: Exception do
            ISIndyUtilsException(Self, E, 'Base LOnDestroy(Self)');
        end;
      // if FLoggingListLock <> nil then
      // While (LoggingListCount > 0) and not FLoggingListLock.TryEnter do
      // Begin
      // Sleep(1000);
      // ISIndyUtilsException(Self, '#' + 'FLoggingListLock.TryEnter');
      // Dec(LoggingListCount);
      // End;
      // FreeAndNil(FLoggingListLock);

      Dec(GCountOfConnections);

      if Assigned(GlobalCountOfComsObjectTypes) then
        GlobalCountOfComsObjectTypes.CountComsTypes(Self, False);

      if Assigned(FConnection) then
      begin
        if FConnection = GlobalSelectDebugTCP then
          GlobalSelectDebugTCP := nil;
        FConnection := nil;
      end;

      HandleCoupleSessionDropReferences;
{$IFDEF fpc}
{$ELSE}
      // try
      // If Assigned(FIOHandler) then
      // if FIOHandler.InputBuffer <> nil then
      // if FIOHandler.Connected then
      // FIOHandler.Close;
      // Except
      // end;
{$ENDIF}
      // FreeAndNil(FFullDupLogList);
      // FreeAndNil(FLogList);
      FreeAndNil(FTCPLock);
    Except
      On E: Exception do
      begin
        ISIndyUtilsException(Self, E, '#' + 'TISIndyTCPBase.Destroy');
      end;
    end;
  finally
    if Self = GlobalSelectDebugChn then
      GlobalSelectDebugChn := nil;
    inherited;
  end;

  // NOTHING OWNED HERE???
  if GblLogAllChlOpenClose then
  Begin
    Msg := 'Exit TISIndyTCPBase Destroy >>' + TextID + #13#10'Object Duration '
      + FChnlStopWatch.Elapsed.ToString + #13#10'Thread =' +
      IntToStr(TThread.CurrentThread.ThreadID);
    WritelnIfPossible(Msg);
    ISIndyUtilsException(Self, '#' + Msg);
  End;
end;

function TISIndyTCPBase.DoFullDuplexIncomingAction(AData: ansistring): Boolean;
Var
  ErrorMsg: ansistring;

begin
  // Result := false;
  ErrorMsg := '';

  if AData <> '' then
    FHoldDuplexTill := FLastFullDplxIncoming + cDuplexInactiveTime;

  Try
    if Assigned(FCoupledSession) then
      FCoupledSession.FullDuplexDispatch(AData, '')
    else if (Assigned(FOnAnsiStringAction) or
      Assigned(FOnSimpleDuplexRemoteAction)) then
    begin
      FLastData := AData;
      if FLastData <> '' then
        if FSynchronizeResults then
          SyncReturn(SyncDuplxAction)
        Else
          SyncDuplxAction;
    end
    Else if AData <> '' then
      ISIndyUtilsException(Self, 'DoFullDuplexIncomingAction' +
        ' # No Support for OnAnsiStringAction or OnSimpleDuplexRemoteAction :: '
        + PortId);
  Except
    On E: Exception do
    Begin
      ErrorMsg := 'Exception DoFullDuplexIncomingAction::' + E.Message;
      ISIndyUtilsException(Self, '#DoFullDuplexIncomingAction:' + ErrorMsg);
    End;
  End;
  Result := ErrorMsg = '';
  if Not Result then
    ISIndyUtilsException(Self, '# DoFullDuplexIncomingAction:' + ErrorMsg);
end;

class function TISIndyTCPBase.EnCodeSrvRefCode(const ASrv: String;
  AServPort: integer): String;
Var
  SrvUrl: string;
begin
  Result := '';
  SrvUrl := Trim(ASrv);
  if SrvUrl = '' then
    Exit;

  if (AServPort < 1) or (AServPort > 99999999) then
    Exit;
  Result := SrvUrl + ':' + IntToStr(AServPort);
end;

class function TISIndyTCPBase.ExpandSrvRefCode(const ACode: string;
  out ASrv: String; out AServPort: integer): Boolean;
Var
  Idp: integer;
  PrtStr: string;
begin
  Result := False;
  Idp := Pos(':', ACode);
  if (Idp < 3) then
    Exit;
  PrtStr := Trim(Copy(ACode, Idp + 1, 255));
  AServPort := StrToIntDef(PrtStr, 0);
  Result := AServPort > 0;
  if not Result then
    ASrv := ''
  else
    ASrv := Copy(ACode, 1, Idp - 1);
end;

function TISIndyTCPBase.FillBufferWithLeftOver(var ABuffer: TIdBytes): integer;

Var
  LenSv, i { , DataCount } : integer;
  buffer: TIdBytes;
begin
  ABuffer := nil; // Reset Buffer
  Result := 0;
{$IFDEF NextGen}
  LenSv := FNextTransactionData.Length;
{$ELSE}
  LenSv := Length(FNextTransactionData);
{$ENDIF}
  // DataCount := 0;
  buffer := nil;
  Try
    // SetLength(ABuffer, (LenSv + DataCount));
    SetLength(ABuffer, LenSv);
    FTotalSessionRead := FTotalSessionRead - LenSv;
    // Will be added again
    for i := 1 to LenSv do
      ABuffer[i - 1] := Ord(FNextTransactionData[i]);

    if (LenSv > 1) And (FNextTransactionData[1] <> CTransactionStart) then
      if FCountFillBufferErrors < 1 then
      Begin
        FCountFillBufferErrors := 50;
        ISIndyUtilsException(Self, '#FillBuffer no Start'#13#10 +
          BytesToTextString(FNextTransactionData));
      End
      Else
        Dec(FCountFillBufferErrors);
    FNextTransactionData := '';
    Result := LenSv;
  Except
    On E: Exception do
      raise EExceptionIsComsNotExpected.Create('Error FillBufferWithLeftOver::'
        + E.Message);
  End;
end;

function TISIndyTCPBase.FullDuplexDispatch(AData: ansistring; AKey: ansistring
{$IFNDEF NextGen}
  = '' // No Default in Next Gen
{$ENDIF} ): Boolean;
var
  ToSend, Sent: LongInt;
  DataToGo, Tst: ansistring;
  Socket: TIdIOHandlerSocket;
{$IFDEF NEXTGEN}
  DebugString: String;
{$ENDIF}
{$IFNDEF  SuppressIPMetering}
  MeteringFlag: Boolean;
begin
  if (Self is TISIndyTCPClient) then
    MeteringFlag := TISIndyTCPClient(Self).TimeStampMetering
    // Must be a client to set metering.
    // Server sessions will follow incoming call
  Else
    MeteringFlag := False;
{$ELSE}
begin
{$ENDIF}
  Result := False;

  If FClosingTcpSocket then
    Exit;

  if Not fFullDuplex then
    SetFullDuplex(true);
  if AData <> '' then
    FHoldDuplexTill := FChnlStopWatch.Elapsed + cDuplexInactiveTime;
  // Can send '' as ping
  If FClosedForcfullyOrGracefully then
    Exit;

  try
    if AKey = '' then
      DataToGo := PackTransaction(cFullDuplexMode + AData,
        FRandomKey{$IFNDEF  SuppressIPMetering}, MeteringFlag)
{$ELSE}
        )
{$ENDIF}
    Else if Pos(AKey, AData) = 1 then
      DataToGo := PackTransaction(AData,
        FRandomKey{$IFNDEF  SuppressIPMetering}, MeteringFlag)
{$ELSE}
        )
{$ENDIF}
    Else
      DataToGo := PackTransaction(AKey + AData,
        FRandomKey{$IFNDEF  SuppressIPMetering}, MeteringFlag)
{$ELSE}
        )
{$ENDIF};
{$IFDEF NEXTGEN}
    ToSend := DataToGo.Length;
    DebugString := DataToGo;
{$ELSE}
    ToSend := Length(DataToGo);
{$ENDIF}
    if ToSend = 0 then
    Begin
      ISIndyUtilsException(Self, 'FullDuplexDispatch #No Duplex Data '
        + TextID);
      Result := False;
      Exit;
    End;

    if ToSend > CMaxDuplexPacket then
    Begin
      ISIndyUtilsException(Self, 'FullDuplexDispatch #Excess Duplex Data '
        + TextID);
      Result := False;
      Exit;
    End;

    If not FClosingTcpSocket Then
      If FConnection <> nil Then
      Begin
        if LockConnectionSkt(Socket) then
        Begin
          Tst := CheckOutputData(DataToGo);
          if Tst <> '' then
            ISIndyUtilsException(Self, 'Bad Data ' + TextID + ' >> ' + Tst);
          Sent := Write(DataToGo);
          Result := Sent = ToSend;
          if Not Result then
            ISIndyUtilsException(Self, 'FullDuplexDispatch #Duplex Data Write='
              + IntToStr(Sent) + ' <> To Send=' + IntToStr(ToSend) + ' '
              + TextID);
        End
        Else
        begin
          ISIndyUtilsException(Self, '#FullDuplexDispatch Not Connected '
            + TextID);
          Result := False;
          FClosedForcfullyOrGracefully := true;
        end;
      End
      Else
      Begin
        ISIndyUtilsException(Self, '#FullDuplexDispatch No Connection '
          + TextID);
        Result := False;
        FClosedForcfullyOrGracefully := true;
      end;
  Except
    On E: Exception do
    Begin
      ISIndyUtilsException(Self, E, '#FullDuplexDispatch ' + TextID);
      Result := False;
    End;
  end;
end;

function TISIndyTCPBase.GetAddress: String;
begin
  Result := GetIPRemote;
end;

function TISIndyTCPBase.GetBlockFromServerFileTransaction(const AFileName
  : ansistring; ABlockStart: Int64; ABlockSz: Int32): ansistring;
var
  BlkStartPtr: ^Int64;
  BlkSzPtr: ^Int32;
  Data: ansistring;
begin
{$IFDEF NEXTGEN}
  Data.Length := 8 { Size(Int64) } + 4 { Size(LongInt) };
  BlkSzPtr := pointer(Data);
  BlkStartPtr := pointer(Int64(pointer(Data)) + 4);
{$ELSE}
  SetLength(Data, 8 { Size(Int64) } + 4 { Size(LongInt) } );
  BlkSzPtr := @Data[1];
  BlkStartPtr := @Data[5];
{$ENDIF}
  BlkStartPtr^ := ABlockStart;
  BlkSzPtr^ := ABlockSz;

  Result := cReadFileTransferBlock + Data + '^' + AFileName;
end;

function TISIndyTCPBase.GetIPRemote: String;
begin
  if fPeerIP = '' then
    RefreshBindingDetails;
  Result := fPeerIP;
end;

function TISIndyTCPBase.GetLocalPort: TIdPort;
begin
  if FPort = 0 then
    RefreshBindingDetails;
  Result := FPort;
end;

function TISIndyTCPBase.GetPort: TIdPort;
begin
  if fPeerPort = 0 then
    RefreshBindingDetails;
  Result := fPeerPort;
end;

procedure TISIndyTCPBase.HandleCoupleSessionDropReferences;
begin
  if FOwnsCoupledSession then
    Try
      if FCoupledSession is TISIndyTCPFullDuplexClient then
        FreeAndNilDuplexChannel(pointer(FCoupledSession))
      else
        FreeAndNil(FCoupledSession);
    Except
      On E: Exception do
      begin
        ApplicationFlagThreadMsg(Self, E, ' Destroy FOwnsCoupledSession');
        ISIndyUtilsException(Self, E, '#' + 'Destroy FOwnsCoupledSession');
      End;
    End
  Else if FCoupledSession <> nil then
    try
      FCoupledSession.FCoupledSession := nil;
      FCoupledSession := nil;
    Except
      On E: Exception do
      begin
        ApplicationFlagThreadMsg(Self, E, ' Drop UnOwned FCoupledSession');
        ISIndyUtilsException(Self, E, '#' + 'Drop UnOwned FCoupledSession');
      End;
    End;
end;

function TISIndyTCPBase.IsUploadAcceptTempFile(AFileName: string): Boolean;
Var
  Tst: String;
begin
  // Result := false;
  Tst := TPath.Combine(Lowercase(FFileAccessBasePath), 'temp');
  Result := Pos(Tst, Lowercase(AFileName)) = 1;
end;

function TISIndyTCPBase.IsValid(AStartOffset: integer; var ABuffer: TIdBytes;
  ACharsRead: integer; out ATransactionSize: Longword;
  out AKey, ANewData: ansistring): Boolean;
Var
  LKey, NewBufferStr: ansistring;
  LTransactionSize: Longword;
  // while testing
  BufferSz: integer;
  Len: integer;
begin
  Result := False;

  // while testing
  FRecoveredValidData := False;

  ANewData := '';
  AKey := '';
  if ABuffer = nil then
    Exit;

  Len := Length(ABuffer);
  if AStartOffset + 8 > Len then
    Exit;
  // <1234KEYADATAADATA
  LKey := AnsiChar(ABuffer[AStartOffset]) + AnsiChar(ABuffer[AStartOffset + 1])
    + AnsiChar(ABuffer[AStartOffset + 2]);

  LKey := AnsiChar(ABuffer[AStartOffset + 5]) +
    AnsiChar(ABuffer[AStartOffset + 6]) + AnsiChar(ABuffer[AStartOffset + 7]);

  Try
    DecodeTransactionTCPType(LKey);
  Except
    Exit
  End;

  LTransactionSize := ABuffer[AStartOffset + 1] + ABuffer[AStartOffset + 2] *
    256 + ABuffer[AStartOffset + 3] * 256 * 256 + ABuffer[AStartOffset + 4] *
    256 * 256 * 256;

  Result := (LTransactionSize > MinTransactionSz) and
    (LTransactionSize < CMaxDuplexPacket);

  if Result then
    if (AStartOffset + LTransactionSize) > Length(ABuffer) then
    Begin
      FNextTransactionData := StringFromBuffer(ABuffer, AStartOffset,
        Length(ABuffer));
      if FNextTransactionData[1 { + ZSISOffset } ] = '<' then
        SetLength(ABuffer, 0) // Contained in FNextTransactionData.
      Else
        raise EExceptionIsComsNotExpected.Create('IsValid Leftover 1 not "<"');

      // while testing
      FRecoveredValidData := true;

    End
    Else
    Begin
      NewBufferStr := StringFromBuffer(ABuffer, AStartOffset, Length(ABuffer));
      ANewData := StringFromBuffer(ABuffer, AStartOffset + MinTransactionSz,
        LTransactionSize);
      FNextTransactionData := StringFromBuffer(ABuffer,
        AStartOffset + LTransactionSize, Length(ABuffer));
      ABuffer := TIdBytes(BufferFromString(NewBufferStr, 1 + ZSISOffset,
        Length(NewBufferStr)));
      AKey := LKey;

      // while testing
      FRecoveredValidData := true;
    End;

  // while testing
  BufferSz := Length(ABuffer);
end;

function TISIndyTCPBase.LocalAddress: ansistring;
Var
  Socket: TIdIOHandlerSocket;
begin
  Result := '';
  if LockConnectionSkt(Socket) then
    Result := Socket.Binding.IP;
end;

function TISIndyTCPBase.LockConnection: Boolean;
Var
  LoopCount: integer;
begin
  Result := False;
  if FTCPLock = nil then
    FTCPLock := TCriticalSection.Create;
  Result := FTCPLock.TryEnter;

  if Not Result then
  Begin
    LoopCount := 5;
    while Not Result And (LoopCount > 0) do
    Begin
{$IFDEF Debug}
      if LoopCount < 2 then
        ApplicationFlagThreadMsg(Self, ' Unable to Lock TCP ' + FBasePortID +
          ' Count=' + IntToStr(LoopCount));
{$ENDIF}
      Dec(LoopCount);
      Sleep(200);
      Result := FTCPLock.TryEnter;
      if Result then
        if LoopCount < 2 then
          ApplicationFlagThreadMsg(Self, ' Resolved Lock TCP ' + FBasePortID);
    End;
  End;

  if Not Result then
    ApplicationFlagThreadMsg(Self, ' ************Unable to Lock TCP ' +
      ' Is Locked By ' + IntToStr(FTcpLockNo))
  Else
    FTcpLockNo := TThread.CurrentThread.ThreadID;
end;

function TISIndyTCPBase.LockConnectionCon(out AConnection
  : TIdTCPConnection): Boolean;
// Returns FConnection is true if connected
Var
  Socket: TIdIOHandlerSocket;
begin
  Result := False;
  AConnection := nil;
  if FConnection = nil then
    Exit;
  If LockConnection then
    try
      AConnection := FConnection;
      Result := LockConnectionSkt(Socket);
    Finally
      LockConnectionFree;
    End
  Else
    ApplicationFlagThreadMsg(Self, 'TCP  Con Lock Failed ' + FBasePortID);
end;

procedure TISIndyTCPBase.LockConnectionFree;
begin
  Try
    FTCPLock.Release;
{$IFDEF Debug}
    // ApplicationFlagThreadMsg(Self, ' Exit Lock TCP ' + FBasePortID);
{$ENDIF}
  Except
    On E: Exception do
      ApplicationFlagThreadMsg(Self, E, ' Exit Lock TCP ' + FBasePortID);
  End;
end;

function TISIndyTCPBase.LockConnectionSkt(out ASocket
  : TIdIOHandlerSocket): Boolean;
// Returns IoHandler and is true if connected
begin
  Result := False;
  ASocket := nil;

  if FConnection = nil then
  begin
    FConnected := False;
    Exit;
  end;
  Try
    if LockConnection then
      Try
        if FConnection <> nil then
          Try
            ASocket := TIdIOHandlerSocket(FConnection.IOHandler);
            if ASocket <> nil then
              Result := ASocket.Connected;
            FConnected := Result;
          Except
            On E: EAccessViolation do
            Begin
              FConnection := nil;
              FConnected := False;
              ApplicationFlagThreadMsg(Self, E, 'TCP SktLock Failed to Connect'
                + FBasePortID);
            End;
            On E: Exception do
              ApplicationFlagThreadMsg(Self, E, 'TCP SktLock Failed to Connect'
                + FBasePortID);
          end;
      Finally
        LockConnectionFree;
      End
    Else
      ApplicationFlagThreadMsg(Self, 'TCP SktLock Failed ' + PortId);
  Except
    On E: Exception do
      ApplicationFlagThreadMsg(Self, E, 'TCP SktLock Failed ' + PortId);
  End;
end;

// procedure TISIndyTCPBase.LogAMessage(AMsg: String);
//
// begin
// Try
// if fFullDuplex then
// AddFullDuplexLogMessage(TextID, AMsg)
// else
// AddLogMessage(TextID, AMsg);
// Log messages may be syncronised causing lock up
// Else if Assigned(FOnLogMsg) then
// FOnLogMsg(TextID, AMsg);
// if GlobalTCPLogAllData then
// ISIndyUtilsException(Self, '#' + 'LogAMessage ' + TextID +
// ' Msg:' + AMsg);
// Except
// On E: Exception do
// ISIndyUtilsException(Self, E, 'LogAMessage ');
// end;
// end;

procedure TISIndyTCPBase.LogTimeStampFail(AData: ansistring; AMessage: string);
var
  TmStmp: TTimeRec;
  Delay: TTimeSpan;
begin
  Delay := FChnlStopWatch.Elapsed - FLastLoggedTimeStampError;
  if Delay > TTimeSpan.FromMinutes(4) then
  // Log only once every Four Minutes
  Begin
    FLastLoggedTimeStampError := FChnlStopWatch.Elapsed;
    ISIndyUtilsException(Self, '#LogTimeStampFail >>' + AMessage);
    if TmStmp.FromTransString(AData) then
      ISIndyUtilsException(Self, '#LogTimeStampFail >>' + 'Time Data Stamp =' +
        TmStmp.AsString + '  ' + PortId)
    Else
      ISIndyUtilsException(Self, '#LogTimeStampFail >>' + 'Bad time data >>' +
        AData + '  ' + PortId);
  end;
end;

function TISIndyTCPBase.PortId: String;
begin
  Result := 'Base';
  // Do not like abstract
end;

procedure TISIndyTCPBase.ProcessHeaderWithLeftOver(Var ABuffer: TIdBytes);
Var
  FromLeftOver: integer;
  Socket: TIdIOHandlerSocket; // Localize
begin
  ABuffer := nil; // Reset Buffer
  FromLeftOver := FillBufferWithLeftOver(ABuffer);
  if FromLeftOver < MinTransactionSz + 1 then
  Begin
    ISIndyUtilsException(Self, 'Small leftover FNextTransactionData is'#13#10 +
      BytesToTextString(FNextTransactionData));
    Try
      if LockConnectionSkt(Socket) then
        Socket.ReadBytes(ABuffer, (MinTransactionSz + 1 - FromLeftOver), true);
    Except
      On E: EIdReadTimeout do
      Begin
        SetLength(ABuffer, FromLeftOver);
        DecWaitAndProcess;
      End;
      On ECg: EIdConnClosedGracefully do
      begin
        ISIndyUtilsException(Self, ECg, 'ProcessHeaderWithLeftOver Ecg '
          + PortId);
        WasClosedForcfullyOrGracefully;
        FConnected := False;
        FConnection := nil;
      end;
      On EIdE: EIdException do
      begin
        ISIndyUtilsException(Self, EIdE, 'ProcessHeaderWithLeftOver EIdE '
          + PortId);
        CloseIsObjGracefully;
        FConnection := nil;
        FConnected := False;
      end;
      On EE: Exception do
      begin
        ISIndyUtilsException(Self, EE, 'ProcessHeaderWithLeftOver EE '
          + PortId);
        CloseIsObjGracefully;
        FConnection := nil;
        FConnected := False;
      end;
    End;
  End;
end;

procedure TISIndyTCPBase.ProcessHeaderWithoutLeftOver(Var ABuffer: TIdBytes);
Var
  Socket: TIdIOHandlerSocket; // Localize
begin
  Try
    ABuffer := nil; // Reset Buffer
    // SetLength(ABuffer,0); done by Apend=false in readbytes
    if LockConnectionSkt(Socket) then
      Socket.ReadBytes(ABuffer, MinTransactionSz + 1, False);
    // +1 to get >
  Except
    On E: EIdReadTimeout do
    Begin
      SetLength(ABuffer, 0);
      DecWaitAndProcess;
    End;
    On ECg: EIdConnClosedGracefully do
    begin
      ISIndyUtilsException(Self, ECg, '#ProcessHeader WithoutLeftOver Ecg '
        + PortId);
      WasClosedForcfullyOrGracefully;
      FConnection := nil;
      FConnected := False;
    end;
    On EIdE: EIdException do
    begin
      ISIndyUtilsException(Self, EIdE, '#ProcessHeader WithoutLeftOver EIdE '
        + PortId);
      CloseIsObjGracefully;
      FConnection := nil;
      FConnected := False;
    end;
    On EE: Exception do
    begin
      ISIndyUtilsException(Self, EE, '#ProcessHeader WithoutLeftOver EE');
      // ISIndyUtilsException(Self,'#ProcessHeader WithoutLeftOver EIdE '
      // + PortId);
      CloseIsObjGracefully;
      FConnection := nil;
      FConnected := False;
    end;
  End;
end;

function TISIndyTCPBase.PutBlockToServerFileTransaction(const AFileName,
  ADataBlock: ansistring; ABlockStart: Int64): ansistring;
var
  BlkStartPtr: ^Int64;
  BlkSzPtr: ^Int32;
  Data: ansistring;
  BlockSz: Int32;

begin
{$IFDEF NEXTGEN}
  BlockSz := ADataBlock.Length;
  Data.Length := 8 { Size(Int64) } + 4 { Size(LongInt) };
  BlkSzPtr := pointer(Data);
  BlkStartPtr := pointer(Int64(pointer(Data)) + 4);
{$ELSE}
  BlockSz := Length(ADataBlock);
  SetLength(Data, 8 { Size(Int64) } + 4 { Size(LongInt) } );
  BlkSzPtr := @Data[1];
  BlkStartPtr := @Data[5];
{$ENDIF}
  BlkStartPtr^ := ABlockStart;
  BlkSzPtr^ := BlockSz;

  Result := cPutFileTransferBlock + Data + '^' + AFileName + '^' + ADataBlock;
end;

class function TISIndyTCPBase.RawToByteArray(AData: RawByteString): TIdBytes;

Var
  Len, Dif, i: integer;
begin
{$IFDEF NEXTGEN}
  Len := AData.Length;
{$ELSE}
  Len := Length(AData);
{$ENDIF}
  SetLength(Result, Len);
  if Len > 0 then
  Begin
{$IFDEF NEXTGEN}
{$ELSE}
    if Low(AData) > 0 then
      Dif := 1
    else
{$ENDIF}
      Dif := 0;
    for i := 0 to High(Result) do
      Result[i] := Byte(AData[i + Dif]);
  End;
end;

function TISIndyTCPBase.ReadATransactionRecord(var ATrnctType
  : TTCPTransactionTypes; var AKey: ansistring): ansistring;
// Wait till data comes in
// Read Transaction

var
  LengthBuffer, LengthNewData, NewTransactionStart, WaitForNextResponse,
    DataCount: integer;
  buffer: TIdBytes;
  TransactionSize: Longword;
  NewData: ansistring;
  ShouldClose: Boolean;
  ss: ansistring;
  Socket: TIdIOHandlerSocket;
begin
  DataCount := 0;
  try
    FThreadID := TThread.CurrentThread.ThreadID;
    FReadInMainThread := FThreadID = MainThreadID;
    // run application process messages on each cycle if main thread
    Result := '';
    NewData := '';
    ATrnctType := FlgEmpty;
    TransactionSize := 8;
    // if fFullDuplex then
    // WaitForNextResponse := 1
    // else
    // WaitForNextResponse := cReadDataWaitCycles;
    if Self is TISIndyTCPClient then
      WaitForNextResponse := cReadDataWaitCycles
    else
      WaitForNextResponse := 1; // TISIndyTCPSvrSession does not wait

    // x FReadDataWait
    while (AKey = '') and (WaitForNextResponse > 0) and
      LockConnectionSkt(Socket) do
    begin
      buffer := nil;
      SetLength(buffer, 0);
      Socket.ReadTimeOut := FReadDataWaitDiv5;
      DataCount := ReadOneTransToBuffer(buffer);
      // FTCPClient knows how much data to expect and will return once read
      // o delay can increase to 25 seconds

      if DataCount = 0 then
      Begin
        if FConnection = nil then
        begin
          ss := 'Thread = ' + IntToStr(FThreadID) + ' Closing ' + PortId;
          WritelnIfPossible(ss);
          ISIndyUtilsException(Self, '#' + ss);
          Exit;
        end
        else
          Dec(WaitForNextResponse);
      End
      else if AnsiChar(buffer[0]) <> CTransactionStart then
      Begin
        ss := BytesToTextString(buffer, 30);
        raise EExceptionIsComsNotExpected.Create
          (' Read A TransactionRecord:: buffer[0]<> "<" ::Buffer=' + ss);
      End;
      // ReadATransactionRecord
      If buffer <> nil then
      Begin
        DecodeIndyTCPBaseTransStart(buffer, DataCount, TransactionSize,
          AKey, NewData);

        ATrnctType := DecodeTransactionTCPType(AKey);
      End;
    End;
    // While No Transaction

{$IFDEF NEXTGEN}
    LengthNewData := NewData.Length;
{$ELSE}
    LengthNewData := Length(NewData);
{$ENDIF}
    if (WaitForNextResponse = 0) and
      ((LengthNewData < 1) or (LengthNewData < TransactionSize + 1)) then
    Begin
      // ss := 'Failed Read#ATransactionRecord WaitForNextResponse =' +
      // IntToStr(WaitForNextResponse) + ' New Data Length =' +
      // IntToStr(LengthNewData) + 'Transaction Sz=' + IntToStr(TransactionSize);
      // if GblRptTimeoutClear then
      // ISIndyUtilsException(Self, ss);
      AKey := '';
      NewData := '';
      Exit;
    End;

    FLastTransactionKey := AKey;
    NewTransactionStart := TransactionSize + 1 + MinTransactionSz;
    LengthBuffer := Length(buffer);
    FTotalSessionRead := FTotalSessionRead + LengthBuffer;

    // Keep Last Data
    if LengthNewData < 10 then
      FLastTransactionEnd := NewData
    else
      FLastTransactionEnd := Copy(NewData, LengthNewData - 5, 10);
    // Keep Last Data

    FNextTransactionData := '';
    If (NewTransactionStart < LengthBuffer) Then
    Begin
      FNextTransactionData := StringFromBuffer(buffer, NewTransactionStart,
        LengthBuffer);
      // Keep Last Data
      FLastTransactionEnd := FLastTransactionEnd + Copy(FNextTransactionData,
        1 + ZSISOffset, 20);
      // Keep Last Data

      if FNextTransactionData <> '' then
        if FNextTransactionData[1] <> CTransactionStart then
        Begin
          ISIndyUtilsException(Self,
            'Read#ATransactionRecord Bad CarryOver "><" '#13#10 +
            BytesToTextString(FNextTransactionData));
        End
        Else if GlobalTCPLogAllData then
          ISIndyUtilsException(Self, TextID + '# Carry Over'#13#10 +
            BytesToTextString(FNextTransactionData));
    End;

{$IFDEF NEXTGEN}
    NewData.Length := TransactionSize;
    { encrypt }
    if (FRandomKey <> '') and (ATrnctType <> FlgError) and (NewData <> '') then
      Encrypt(TransactionSize, pointer(NewData), FRandomKey.Length,
        pointer(FRandomKey));
    { encrypt }
{$ELSE}
    SetLength(NewData, TransactionSize);
    { encrypt }
    if (FRandomKey <> '') and (ATrnctType <> FlgError) and (NewData <> '') then
      Encrypt(TransactionSize, @NewData[1], Length(FRandomKey), @FRandomKey[1]);
    { encrypt }
{$ENDIF}
{$IFNDEF  SuppressIPMetering}
    if TransactionSize > 2 then
      if Pos(cIPTimedMetering, NewData) > 2 then
        NewData := NewData + AddMeteredTimeRecAsString('RD');
{$ENDIF}
    // Keep Last Data
    FLastTransactionKey := AKey;
    FLastTransactionSz := IntToStr(TransactionSize);
    // Keep Last Data
    Result := NewData;
    if GlobalTCPLogAllData then
      ISIndyUtilsException(Self, TextID + ' Decrypt'#13#10 +
        BytesToTextString(NewData, 50));
  Except
    On E: Exception do
    Begin
      ISIndyUtilsException(Self, E, 'Read#ATransactionRecord ' + PortId);
      raise EExceptionIsComsNotExpected.Create('Read#ATransactionRecord B:: ' +
        E.Message);
    End;
  end;
end;

// function TISIndyTCPBase.ReadFullDuplexLogMessage: String;
// begin
// if FFullDupLogList = nil then
// Result := ''
// Else
// Try
// While Not FLoggingListLock.TryEnter do
// Sleep(1000);
// Result := FFullDupLogList.Text;
// FFullDupLogList.Clear;
// Finally
// FLoggingListLock.Release;
// End;
// end;

// function TISIndyTCPBase.ReadLogMessage: String;
// begin
// Try
// if FLogList = nil then
// Result := ''
// Else
// Try
// While Not FLoggingListLock.TryEnter do
// Sleep(1000);
// Result := FLogList.Text;
// if FLogsMissed > 0 then
// Result := Result + #13#10 + 'Missed msgs=' + IntToStr(FLogsMissed);
// FLogList.Clear;
// FLogsMissed := 0;
// Finally
// FLoggingListLock.Release;
// End;
// Except
// On E: Exception do
// ISIndyUtilsException(Self, E, 'ReadLogMessage');
//
// End;
// end;

function TISIndyTCPBase.ReadOneTransToBuffer(var ABuffer: TIdBytes): integer;
// Wait till data comes in
// Read Transaction Start to get Transaction size
// Read rest of transaction
// If times out without data cycle five times <WaitCount>
// Run application process messages on each cycle if main thread
Var
  FullTransactionDataSz: Longword;
  Key, Data: ansistring;
  InitialRead, StillToRead: integer;
  ss: string;
{$IFNDEF  SuppressIPMetering}
  ReadTicks: TTimeSpan;
begin
  ReadTicks := FChnlStopWatch.Elapsed;
{$ELSE}
begin
{$ENDIF}
  Result := 0;
  if FConnection = nil then
    Exit;
  FConnected := true; // assume
  FReadWaitCount := 5;
  while FConnected and (Result = 0) and (FReadWaitCount > 0) do
    Try
      ABuffer := nil; // Reset Buffer
      SetLength(ABuffer, 0);
      if FNextTransactionData <> '' then
        ProcessHeaderWithLeftOver(ABuffer)
      Else
        ProcessHeaderWithoutLeftOver(ABuffer);
      // Exception on Timeout - Try again (5 Times)

      InitialRead := Length(ABuffer);
      if InitialRead < MinTransactionSz + 1 then
      Begin
        if InitialRead > 0 then
          FNextTransactionData := BufferAsAnsi(ABuffer)
        else
          FNextTransactionData := '';
        // if FReadWaitCount < 1 then
        // if GblRptTimeoutClear then
        // ISIndyUtilsException(Self,
        // 'ReadOne#TransToBuffer :: InitialRead < MinTransactionSz + 1 (' +
        // IntToStr(InitialRead) + ')');
      End
      Else
      Begin
{$IFDEF DEBUG}
        ss := BytesToTextString(ABuffer, 50);
{$ENDIF}
        try // ReadOneTransToBuffer
          DecodeIndyTCPBaseTransStart(ABuffer, InitialRead,
            FullTransactionDataSz, Key, Data);
        Except
          On E: EExceptionIsComsBadStart do
            Try
              RecoverReadPosition(ABuffer, InitialRead, FullTransactionDataSz,
                Key, Data);
            Except
              On E: Exception do
              begin
                ISIndyUtilsException(Self, E,
                  'ReadOneTransToBuffer-RecoverReadPosition');
                ApplicationFlagThreadMsg
                  ('Exception ReadOneTransToBuffer-RecoverReadPosition');
                Key := '';
                Data := '';
                FullTransactionDataSz := 0;
              End;
            end;
        end;
        // <1234KEYADATAADATAADATAADATAADATAADATAADATAADATAADATAADATAADATAADATA>

        InitialRead := Length(ABuffer);
        if FullTransactionDataSz > 0 then
        Begin
          InitialRead := Length(ABuffer);
          StillToRead := FullTransactionDataSz + MinTransactionSz + 1 -
            InitialRead;
          if (StillToRead > 0) then
            ReadRestOfTransaction(ABuffer, FullTransactionDataSz);
        End
        Else
        Begin
          // Exit//nothing found
        End;
      End;

      InitialRead := Length(ABuffer);
      if InitialRead > (FullTransactionDataSz + MinTransactionSz) then
      begin
        if ABuffer[FullTransactionDataSz + MinTransactionSz] <>
          Ord(CTransactionEnd) then
        Begin
          ss := BytesToTextString
            (Copy(ABuffer, FullTransactionDataSz + MinTransactionSz - 5, 10));

          ISIndyUtilsException(Self, 'ReadOne#TransToBuffer no CTransactionEnd'
            + #13#10 + ss);
        End;
      end;
      // else
      // ISIndyUtilsException(Self, 'ReadOne#TransToBuffer Too Little Data Sz ='
      // + IntToStr(InitialRead) + ' Req=' + IntToStr(FullTransactionDataSz +
      // MinTransactionSz));

{$IFDEF DEBUG}
      ss := BytesToTextString(ABuffer, 30);
{$ENDIF}
      Result := Length(ABuffer);

{$IFNDEF  SuppressIPMetering}
      UpdateReadStats(ReadTicks, FChnlStopWatch.Elapsed);
{$ENDIF}
    Except
      On E: EIdReadTimeout do
      begin
        DecWaitAndProcess;
        // while testing
        FRecoveredValidData := False;
      end;
      On ECg: EIdConnClosedGracefully do
      Begin
        ISIndyUtilsException(Self, ECg, 'Read#OneTransToBuffer A');
        ApplicationFlagThreadMsg('ReadOneTransToBuffer A');
        FReadWaitCount := 0;
        FConnection := nil;
        // while testing
        FRecoveredValidData := False;
      end;
      On Ep: EInvalidPointer do
      begin
        ISIndyUtilsException(Self, Ep, 'Read#OneTransToBuffer B');
        ApplicationFlagThreadMsg('ReadOneTransToBuffer B');
        FReadWaitCount := 0;
        FConnection := nil;
        // while testing
        FRecoveredValidData := False;
      end;
      On ECms: EExceptionIsComsNotExpected do
      begin
        ISIndyUtilsException(Self, ECms, 'Read#OneTransToBuffer C');
        ApplicationFlagThreadMsg('ReadOneTransToBuffer C');
        FReadWaitCount := 0;
        FConnection := nil;
        // while testing
        FRecoveredValidData := False;
      end;
      On E: Exception do
      begin
        ApplicationFlagThreadMsg('ReadOneTransToBuffer D');
        ISIndyUtilsException(Self, E, 'Read#OneTransToBuffer D');
        FReadWaitCount := 0;
        FConnection := nil;
        // while testing
        FRecoveredValidData := False;
      end;
    end; // Except On E.....

  // while testing
  FRecoveredValidData := False;

  if FConnection = nil then
    WasClosedForcfullyOrGracefully;
end;

procedure TISIndyTCPBase.ReadRestOfTransaction(var ABuffer: TIdBytes;
  AFullTransactionDataSz: integer);
Var
  StillToRead, ReadRestLoopCount, BufferLen: integer;
  Socket: TIdIOHandlerSocket; // Localize
begin
  Try
    ReadRestLoopCount := 50;
    if AFullTransactionDataSz < 1 then
      Exit;

    BufferLen := Length(ABuffer);
    StillToRead := AFullTransactionDataSz + MinTransactionSz + 1 - BufferLen;

    While (FConnection <> nil) and (StillToRead > 0) and
      (ReadRestLoopCount > 0) Do
    Begin
      Try
        if LockConnectionSkt(Socket) then
          Socket.ReadBytes(ABuffer, -1, true);
      Except
        On Et: EIdReadTimeout do
        begin
          DecWaitAndProcess;
          ISIndyUtilsException(Self, Et,
            'Read#RestOfTransaction TimeOut Not Expected');
        end;
        On E: Exception do
        begin
          ISIndyUtilsException(Self, E,
            'Read#RestOfTransaction Exception in Read');
          ApplicationFlagThreadMsg('ReadRestOfTransaction Exception in Read::' +
            E.Message);
          WasClosedForcfullyOrGracefully;
        end;
      End;
      // Read All available
      if BufferLen >= Length(ABuffer) Then
        Dec(ReadRestLoopCount, 3); // Go faster if no data

      BufferLen := Length(ABuffer);
      StillToRead := AFullTransactionDataSz + MinTransactionSz + 1 - BufferLen;

      if StillToRead > 0 then
      Begin
        Dec(ReadRestLoopCount);
        if ReadRestLoopCount < 0 then
          DecWaitAndProcess;
        Sleep(10); // Could be 10x50 mscs
      End;
    End;
  Except
    On E: Exception do
    Begin
      ISIndyUtilsException(Self, E, '#ReadRestOfTransaction');
      ApplicationFlagThreadMsg('ReadRestOfTransaction Exp::' + E.Message);
    End;
  End;
end;

function TISIndyTCPBase.RecentData(AGap: TTimeSpan): Boolean;
Var
  Tst: TTimeSpan;
begin
  Tst := FChnlStopWatch.Elapsed.Subtract(AGap);
  Result := Tst < FLastFullDplxIncoming;
end;

procedure TISIndyTCPBase.RecoverReadPosition(var ABuffer: TIdBytes;
  ACharsRead: integer; out ATransactionSize: Longword;
  out AKey, ANewData: ansistring);
Var
  MsgBuf: TIdBytes;
  Msg: ansistring;
  OldBuffer: TIdBytes;
  BufStrtOffset, LastStrtOffset, BufEndOffset, BufNxtOffset, DataRead,
    BufferSz: integer;
  Socket: TIdIOHandlerSocket; // Localize
  // Reads all data currently available into buffer  Timeout=msecs
  // Slides along data looking for <1234KEYADATAADATA
  // If it finds a valid transaction start
  // returns the buffer at the start point
  // reads the full transaction into the buffer if necessary
  // returns Key, Transaction SZ and Data
  // reports on error resolution
begin
  ISIndyUtilsException(Self, 'Recover#ReadPosition Start ACharsRead=' +
    IntToStr(ACharsRead));
  ApplicationFlagThreadMsg('RecoverReadPosition');
  if FConnection = nil then
    Exit;
  if FConnection.Socket = nil then
    Exit;

  BufferSz := Length(ABuffer);
  BufStrtOffset := 0;
  BufEndOffset := 0;
  BufNxtOffset := 0;
  if BufferSz < 1 then
    raise EExceptionIsComsNotExpected.Create
      ('Error Recover#ReadPosition Empty Buffer');

  if AnsiChar(ABuffer[0]) = '<' then
    raise EExceptionIsComsNotExpected.Create
      ('Error Recover#ReadPosition Buffer 0 "<"');

  DataRead := 0;
  Try
    if LockConnectionSkt(Socket) then
      Socket.ReadBytes(ABuffer, -1, true);
  Except
    On E: Exception do
    Begin
      ISIndyUtilsException(Self, E, 'Recover#ReadPosition shd not be here');
      if DataRead <> 0 then
        ISIndyUtilsException(Self, E, 'Recover#ReadPosition DataRead<>0 ');
    End;
  End;
  Try
    DataRead := Length(ABuffer);
    if DataRead <= BufferSz then
      ISIndyUtilsException(Self, 'Recover#ReadPosition DataRead <= BufferSz');
    BufferSz := Length(ABuffer);

    BufNxtOffset := 0;
    BufStrtOffset := BufferPosAC('<', BufNxtOffset, BufferSz, ABuffer);
    // BufEndOffset := BufferPosAC('>', BufNxtOffset, BufferSz, ABuffer);
    // moves start nono
  Except
    On E: Exception do
      ISIndyUtilsException(Self, E, 'Recover#ReadPosition Find Next><');
  End;

  while (BufStrtOffset > 0) do
    Try
      if BufStrtOffset > 0 then
      begin
        LastStrtOffset := BufStrtOffset;
        if IsValid(BufStrtOffset, ABuffer, ACharsRead, ATransactionSize, AKey,
          ANewData) then
          Exit;
        // Else if BufStrtOffset > 0 then
        // BufStrtOffset := BufferPosAC('<', BufNxtOffset, BufferSz, ABuffer);

        BufEndOffset := BufStrtOffset - 1;
      end;

      if BufEndOffset > 0 then
        if ABuffer[BufEndOffset] = Ord('>') then
        Begin
          if BufEndOffset > 5 then
            MsgBuf := (Copy(ABuffer, BufEndOffset - 4, 20))
          else
            MsgBuf := (Copy(ABuffer, BufEndOffset, 20));
          Msg := BytesToTextString(MsgBuf);

          ISIndyUtilsException(Self,
            'Recover#ReadPosition "><" Found '#13#10 + Msg);
        end;

      BufStrtOffset := BufferPosAC('<', BufNxtOffset, BufferSz, ABuffer);
      if BufStrtOffset < 1 then
      Begin // there is no valid data in buffer
        if (LastStrtOffset > 1) and
          (LastStrtOffset > (BufferSz - 2 * MinTransactionSz)) then
        begin
          OldBuffer := ABuffer;
          ABuffer := Copy(OldBuffer, LastStrtOffset, BufferSz);
          SetLength(OldBuffer, 0);
          Exit;
        end
        else // there is no valid header in buffer
          SetLength(ABuffer, 0);
      End;
    Except
      On E: Exception do
      Begin
        ISIndyUtilsException(Self, E, 'Recover#ReadPosition Loop');
        BufStrtOffset := -1;
        BufEndOffset := -1;
      End;
    End;
end;

function TISIndyTCPBase.RecoverTrnsString(AData: ansistring): String;
Var
{$IFDEF NextGen}
  Tst: Char;
{$ELSE}
  Tst: AnsiChar;
{$ENDIF}
  AStr: ansistring;
begin
  Result := '';
  if Length(AData) > 2 then
  Begin
{$IFDEF NextGen}
    Tst := AData[0];
    AStr := Copy(AData, 2, Length(AData));
{$ELSE}
    Tst := AData[1];
    AStr := Copy(AData, 3, Length(AData));
{$ENDIF}
    case Tst of
      'A':
        Result := DeCompressUnicode(AStr);
      'U':
        Result := AnsiAsUnicode(AStr);
    end;
  End;
end;

procedure TISIndyTCPBase.RefreshBindingDetails;
Var
  Socket: TIdIOHandlerSocket; // localize
begin
  if Not LockConnectionSkt(Socket) then
  begin
    if fPeerIP = '' then
      fPeerIP := '<No Address>';
    if fPeerIP[1] <> '<' then
    Begin
      fPeerIP := '<' + fPeerIP + '>';
      FIP := '<' + FIP + '>';
    End;
    FBasePortID := fPeerIP + IntToStr(fPeerPort) + FIP + IntToStr(FPort);
    Exit;
  end;

  if (Socket.Binding = nil) then
  begin
    if fPeerIP = '' then
      fPeerIP := '<No Address>';
    if fPeerIP[1] <> '<' then
    Begin
      fPeerIP := '<' + fPeerIP + '>';
      FIP := '<' + FIP + '>';
    End;
    FBasePortID := fPeerIP + IntToStr(fPeerPort) + FIP + IntToStr(FPort);
    Exit;
  end
  Else
  begin
    fPeerIP := Socket.Binding.PeerIP;
    FIP := Socket.Binding.IP;
    fPeerPort := Socket.Binding.PeerPort;
    FPort := Socket.Binding.Port;
    FBasePortID := fPeerIP + ':' + IntToStr(fPeerPort) + ' ' + FIP + ':' +
      IntToStr(FPort);
  end;
end;

function TISIndyTCPBase.RemoteAddress: ansistring;
Var
  Socket: TIdIOHandlerSocket;
begin
  Try
    Result := 'No Connection';
    if FConnection = nil then
      Exit;

    if LockConnectionSkt(Socket) then
      Result := Socket.Binding.PeerIP
    Else if FConnection.IOHandler <> nil then
      Result := DecodeIpAddress(PAnsiChar(FConnection.IOHandler.Host));

  Except
    On E: Exception do
      Result := 'Exception in RemoteAddress:' + E.Message;
  end;
end;

procedure TISIndyTCPBase.SendTransaction(AData: ansistring;
  out ATrnctType: TTCPTransactionTypes; out AKey, ANewData: ansistring);
// Blocking transaction On full Duplex Session
// SetFullDuplex will
// Will Wait until readThread Releases
var
  ToSend: LongInt;
  ErrorCount: integer;
  SaveDuplex: Boolean;
begin
  SaveDuplex := fFullDuplex;
  try
    Try
      if SaveDuplex then
        SetFullDuplex(False);
      // On full Duplex Client Session
      // SetFullDuplex will
      // Wait until readThread Releases
      FClosedForcfullyOrGracefully := False;
{$IFDEF NEXTGEN}
      ToSend := AData.Length;
{$ELSE}
      ToSend := Length(AData);
{$ENDIF}
      ANewData := '';
      AKey := '';
      if ToSend = 0 then
        Exit;
      // ReadLoopCount: Integer;
      ErrorCount := 5;
      while (ANewData = '') and (AKey = '') and (ErrorCount > 0) and
        (FConnection <> nil) do
        try
          if FConnection = nil then
            ErrorCount := 0
          else if Not FConnection.Connected then
            ErrorCount := 0
          Else If (Write(AData) <> ToSend) then
            Dec(ErrorCount)
          Else
          begin
            ANewData := ReadATransactionRecord(ATrnctType, AKey);
            if ATrnctType = FullDuplexMode then
            Begin
              ISIndyUtilsException(Self, TextID + '# FDM Read Data=' +
                ANewData);
              If Not DoFullDuplexIncomingAction(AData) then
                ISIndyUtilsException(Self, TextID + '# FDM Read Data Fail');
              ANewData := '';
              AKey := '';
              ATrnctType := SmpAct;
              FLastFullDplxIncoming := FChnlStopWatch.Elapsed;
            End
            else;
            if ATrnctType <> FlgError then
              FLastFullDplxIncoming := FChnlStopWatch.Elapsed;

            If ANewData = '' then
              if FClosedForcfullyOrGracefully then
                Exit
              Else
                Dec(ErrorCount);
          end;
        except
          on E: Exception do
          begin
            ISIndyUtilsException(Self, E,
              'Error SendTransaction - Send Remote Transaction::');
            Dec(ErrorCount);
            if (ErrorCount < 1) then
              raise EExceptionIsComsNotExpected.Create
                ('SendTransaction - Send Remote Transaction::' + E.Message);

          end;
        end;
    except
      on E: Exception do
        raise EExceptionIsComsNotExpected.Create('Send Remote Transaction::' +
          E.Message);
    end;
  finally
    if SaveDuplex then
      SetFullDuplex(true);
  end;
  if ATrnctType = FlgError then
    ISIndyUtilsException(Self, 'Error Return:' + BytesToLogText(AData));
  // LogAMessage('Error Return:' + BytesToLogText(AData));
end;

procedure TISIndyTCPBase.SetAddress(const Value: String);
begin
  fPeerIP := Value;
end;

procedure TISIndyTCPBase.SetConnection(AConnection: TIdTCPConnection);
begin
  Try
    if LockConnection then
      Try
        // while testing
        // if AConnection <> nil then
        // if FConnection <> nil then
        // If (FConnection is TIsTrackIdTCPClientConnection) then
        // ApplicationFlagThreadMsg
        // ('FConnection is TIsTrackIdTCPClientConnection')
        // Else
        // ApplicationFlagThreadMsg
        // ('Set Connection not TIsTrackIdTCPClientConnection');

        if FConnection <> nil then
          if FConnection <> AConnection then
          Begin
            If (FConnection is TIsTrackIdTCPClientConnection) then
              FreeAndNil(FConnection)
            else
              FConnection := nil;
            // Probably owned by a server
          End;

        FConnection := AConnection;
        if FConnection = nil then
        begin
          RefreshBindingDetails;
          Exit;
        end;

        RefreshBindingDetails;
      Finally
        LockConnectionFree;
      End
    Else
      ApplicationFlagThreadMsg(Self, 'No Lock in Set Connection');

    if GblLogAllChlOpenClose then
      ISIndyUtilsException(Self, '# Set Connection ' + TextID);
  Except
    On E: Exception Do
      ApplicationFlagThreadMsg(Self, E, 'SetConnection');
  End;
end;

procedure TISIndyTCPBase.SetFileAccessBasePath(const Value: String);
Var
  s: String;
begin
  if Value = '' then
    FFileAccessBasePath := ''
  else
  Begin
    s := TPath.GetFullPath(Value);
    FFileAccessBasePath := s;
  end;
end;

procedure TISIndyTCPBase.SetFullDuplex(Val: Boolean);
begin
  // No Action
end;

procedure TISIndyTCPBase.SetPort(const Value: TIdPort);
begin
  fPeerPort := Value;
end;

function TISIndyTCPBase.SimpleRemoteAction(const AFunction: ansistring)
  : ansistring;
begin
  Result := cSimpleRemoteAction + AFunction;
end;

Class function TISIndyTCPBase.StreamAsString(AStrm: Tstream): ansistring;
var
  Sz: Int64;
{$IFNDEF NextGen}
  st: LongInt;
  Rptr: PAnsiChar;
{$ENDIF}
begin
  Result := '';
  if AStrm = nil then
    Exit;

  AStrm.Seek(LongInt(0), soFromBeginning);
  Sz := AStrm.Size;
  // if Sz > 2000000000 then
  // raise EExceptionIsComsNotExpected.Create('StreamAsString');
  // if Sz > 20000000 then
  // raise EExceptionIsComsNotExpected.Create('StreamAsString 20 Meg Limit');
  if Sz > 30000050 then // CurrentMax Block Size
    raise EExceptionIsComsNotExpected.Create('StreamAsString 30 Meg Limit');
{$IFDEF NextGen}
  Result.ReadBytesFrmStrm(AStrm, Sz);
{$ELSE}
  SetLength(Result, Sz);
  Rptr := PAnsiChar(Result);
  st := Sz;
  st := AStrm.Read(Rptr[0], st);
  if st < Sz then
    SetLength(Result, st);
{$ENDIF}
end;

procedure TISIndyTCPBase.SyncDuplxAction;
Var
  Rtn: ansistring;
begin
  if Assigned(FOnSimpleDuplexRemoteAction) then
    Rtn := FOnSimpleDuplexRemoteAction(FLastData, Self)
  else if Assigned(FOnAnsiStringAction) then
    Rtn := FOnAnsiStringAction(FLastData, Self)
  else
    Exit;
  if Rtn <> '' then
    if FullDuplexDispatch(Rtn, '') then
    begin
      if GlobalTCPLogAllData then
        ISIndyUtilsException(Self,
          '#' + 'SyncDuplxAction Replied with>>' + Rtn);
    end
    else
    begin
      ISIndyUtilsException(Self,
        '#' + 'SyncDuplxAction Dispatch Fail ::' + Rtn);
    end;
end;

procedure TISIndyTCPBase.SyncReturn(AMethod: TThreadMethod);
Var
  ThisThread: TThread;
begin
  if FClosingTcpSocket then
  Begin
    ISIndyUtilsException(Self, 'SyncReturn FClosingTcpSocket');
    Exit;
  End;
  if IsNotMainThread then
  begin
    // Warning: Do not call Synchronize from
    // within the main thread. This can cause an infinite loop.
    ThisThread := TThread.CurrentThread;
    ThisThread.Synchronize(ThisThread, AMethod);
  end
  else
    AMethod;
end;

function TISIndyTCPBase.TextID: String;
begin
  Result := 'Base';
  // Do not like abstract
end;

// function TISIndyTCPBase.TextThreadDetails: String;
// begin
// if FReadInMainThread then
// Result := 'Main Thread Read'
// Else
// Result := 'Rd Thrd is ' + IntToStr(FThreadID);
// end;

{$IFNDEF  SuppressIPMetering}

function TISIndyTCPBase.TickStatsAsString: String;
Var
  SD: Double;
begin
  Result := TextID + '  (' +
  // IntToStr(FDisPatchSamples) + ' Dispatched )(' +
    IntToStr(FReadTmSamples) + ' Read )';
  // + IntToStr(FProcTmSamples) + ' Processed )';

  if FMaxReadTm > 0.0000000000001 then
  Begin
    SD := (CalDoubleStdDevFromSumOfSquares(FAveReadSumSqs, FReadTmSamples));
    if SD > 0.0000000001 then
      Result := Result + #13#10' Read ' + FormatFloat('###0.000 MSecs',
        FAveReadTm / 10000) + ' Max' + FormatFloat('(0.000)',
        FMaxReadTm / 10000) + ' Min' + FormatFloat('(0.0000)',
        FMinReadTm / 10000) + ' SD' + FormatFloat('(0.0000)', SD / 10000)
    Else
      Result := Result + #13#10' Read ' + FormatFloat('###0.000 MSecs',
        FAveReadTm / 10000) + ' Max' + FormatFloat('(0.0000)',
        FMaxReadTm / 10000) + ' Min' + FormatFloat('(0.0000)',
        FMinReadTm / 10000);
  End;
end;

procedure TISIndyTCPBase.UpdateReadStats(AStartTicks, AEndTicks: TTimeSpan);
Var
  SampleTicks: Double;
begin
  SampleTicks := AEndTicks.Subtract(AStartTicks).Ticks;
  Inc(FReadTmSamples);
  if SampleTicks > FMaxReadTm then
    FMaxReadTm := SampleTicks;
  if (SampleTicks < FMinReadTm) or (FMinReadTm < 0.000000001) then
    FMinReadTm := SampleTicks;
  CalNewDoubleAverageAndSumOfSquares(SampleTicks, FAveReadTm, FAveReadSumSqs,
    FReadTmSamples)
end;
{$ENDIF}

function TISIndyTCPBase.WaitForData(AWaitTime: integer): Boolean;
Var
  LCount, LocalWait: integer;
  Socket: TIdIOHandlerSocket;
begin
  Result := False;
  if FConnection = nil then
    Exit;
  if not FConnection.Connected then
    Exit;

  LocalWait := 1;
  if AWaitTime < 1 then
    LCount := 1
  else
  begin
    if AWaitTime < 20 then
      LocalWait := 1
    Else
      LocalWait := 10;
    if LocalWait < 1 then
      LocalWait := 1;
    LCount := AWaitTime div LocalWait;
  end;
  while not Result and (LCount > 0) and (FConnection <> nil) do
  begin
    If LockConnectionSkt(Socket) then
      Result := not Socket.InputBufferIsEmpty;
    if not Result then
    begin
      Sleep(LocalWait);
      TIdAntiFreezeBase.DoProcess;
    end;
    Dec(LCount);
  end;
end;

procedure TISIndyTCPBase.WasClosedForcfullyOrGracefully;
Var
  Duration: TTimeSpan;
  LConnection: TIdTCPConnection;
  Socket: TIdIOHandlerSocket;
begin
  Duration := FChnlStopWatch.Elapsed;
  Try
    // while testing
    ApplicationFlagThreadMsg(Self, 'Base WasClosedForcfullyOrGracefully '
      + PortId);
     if GblLogAllChlOpenClose then
    ISIndyUtilsException(Self,
      TextID + ' # WasClosedForcfullyOrGracefully Object Duration ' +
      Duration.ToString);

    LockConnectionCon(LConnection);
    If LConnection <> nil then
    Begin
      if not(Self is TISIndyTCPClient) then // is a server session
      Begin
        ISIndyUtilsException(Self,
          TextID + '# Server Connection in Close Gracfully');

        If LockConnectionCon(LConnection) then
          ISIndyUtilsException(Self,
            TextID + '# Server Connection Connected in Close Gracfully');
        FConnection := nil;
      end;
    End;

    If LockConnectionCon(LConnection) then
    begin
      LConnection.Disconnect(true);
      // FConnection.Disconnect(false);
      FConnection := nil;
      Sleep(1000);
    End;

    SetConnection(FConnection);
    FClosedForcfullyOrGracefully := true;
  Except
    on EE: EInvalidPointer do
    begin
      ApplicationFlagThreadMsg
        (Self,EE,'EE TISIndyTCPBase.WasClosedForcfullyOrGracefullyock::');
      FConnection := nil;
    end;
    on E: Exception do
    begin
      ApplicationFlagThreadMsg(Self, E,
        '#TISIndyTCPBase.WasClosedForcfullyOrGracefully');
      FConnection := nil;
    end;
  end;
end;

procedure TISIndyTCPBase.WorkBeginEvent(ASender: TObject; AWorkMode: TWorkMode;
  AWorkCountMax: Int64);
begin
  if ASender = FConnection then // set breakpoints
    case AWorkMode of
      wmRead:
        ;
      wmWrite:
        ;
    end;
end;

// Activates Work Action Functions where you can set breakpoints for this specific object
procedure TISIndyTCPBase.WorkEnableBeginActionEndBreakpoints;
begin
  if FConnection = nil then
    Exit;
  Try
    FConnection.OnWorkBegin := WorkBeginEvent;
    FConnection.OnWork := WorkEvent;
    FConnection.OnWorkEnd := WorkEndEvent;
  Except
  End;
end;

procedure TISIndyTCPBase.WorkEndEvent(ASender: TObject; AWorkMode: TWorkMode);
begin
  if ASender = FConnection then
    // set breakpoints
    case AWorkMode of
      wmRead:
        ;
      wmWrite:
        ;
    end;
end;

procedure TISIndyTCPBase.WorkEvent(ASender: TObject; AWorkMode: TWorkMode;
  AWorkCount: Int64);
begin
  if ASender = FConnection then
    // set breakpoints
    case AWorkMode of
      wmRead:
        ;
      wmWrite:
        ;
    end;
end;

function TISIndyTCPBase.Write(AData: RawByteString): integer;
Var
  LBuffer: TIdBytes;
  LLen: integer;
  Socket: TIdIOHandlerSocket;
begin
  Result := 0;
  if FClosingTcpSocket then
    Exit;

  LBuffer := RawToByteArray(AData);
  LLen := Length(LBuffer);
  if LLen > 0 then
    Try
      if LockConnectionSkt(Socket) then
        Socket.WriteDirect(LBuffer, LLen, 0)
      else
        LLen := 0;

      Result := LLen;

      If CheckWriteBusy Then
      begin
        if GlobalTCPLogAllData then
          ISIndyUtilsException(Self, '#Write more than ' + IntToStr(CVLrgeBusy)
            + ' per hour ' + TextID + ' Data =' + AData);
        Sleep(1000);
      end;
    Except
      On E: EIdConnClosedGracefully do
      Begin
        if GblLogAllChlOpenClose then
          ApplicationFlagThreadMsg(Self, E, 'Closed Gracefully On Write::'
            + PortId);
        WasClosedForcfullyOrGracefully;
        Result := 0;
      end;
      On ESkt: EIdSocketError do
      Begin
        if GblLogAllChlOpenClose then
          ApplicationFlagThreadMsg(Self, ESkt,
            'Unexpected Socket Error On Write::' + PortId);
        WasClosedForcfullyOrGracefully;
        Result := 0;
      end;
      On E: EAccessViolation Do
      Begin
        ApplicationFlagThreadMsg(Self, E, 'Seems Connection is Gone On Write::'
          + PortId);
        FConnection := nil;
        Result := 0;
      End;
      On E: Exception do
      Begin
        if GblLogAllChlOpenClose then
          ApplicationFlagThreadMsg(Self, E, 'Unexpected Exception On Write::'
            + PortId);
        WasClosedForcfullyOrGracefully;
        Result := 0;
      End;
    End;
end;

{$IFDEF NextGen}
// Remote Transaction Keys 3 Chars as functions
{ From Db Implementation
  Function cBuildIndexTransaction: ansistring;
  Begin
  Result := 'Bit';
  end;

  Function cBuildNewLockFileTransaction: ansistring;
  Begin
  Result := 'Blt';
  end;

  Function cClassIndexTransaction: ansistring;
  Begin
  Result := 'Cit';
  end;

  Function cDeleteIndexObjTransaction: ansistring;
  Begin
  Result := 'Dot';
  end;

  Function cGetTotalObjectsTransaction: ansistring;
  Begin
  Result := 'Got';
  end;

  Function cLoadRegisterObjectTransaction: ansistring;
  Begin
  Result := 'Lrt';
  end;

  Function cLockUnlockIndexTransaction: ansistring;
  Begin
  Result := 'Lut';
  end;

  Function cPopStmTransaction: ansistring;
  Begin
  Result := 'Pot';
  end;

  Function cPutStmTransaction: ansistring;
  Begin
  Result := 'Put';
  end;

  Function cRegisterObjectTransaction: ansistring;
  Begin
  Result := 'Rot';
  end;

  Function cRefreshSupIndexList: ansistring;
  Begin
  Result := 'Rst';
  end;
  Function cPartTransactionData: ansistring;
  Begin
  Result := 'Ptd';
  end;

  Function cSaveIndexfileTransaction: ansistring;
  Begin
  Result := 'Sit';
  end;
  // = ;
}

Function cStartConnection: ansistring;
Begin
  Result := 'Sct';
end;

Function cSimpleRemoteAction: ansistring;
Begin
  Result := 'Smp';
end;
// = ;

Function cReadFileTransferBlock: ansistring;
Begin
  Result := 'FtB';
end;
// = ;

Function cPutFileTransferBlock: ansistring;
Begin
  Result := 'PtB';
end;

Function cReturnError: ansistring;
Begin
  Result := 'Err';
end;

Function cIdleFlag: ansistring;
Begin
  Result := 'NUL';
end;

Function cFullDuplexMode: ansistring;
Begin
  Result := 'FDM';
end;

Function cMvRawStrm: ansistring;
Begin
  Result := 'MvR';
end;

Function cMvStr: ansistring;
Begin
  Result := 'Mvs';
end;

Function cReturnEcho: ansistring;
Begin
  Result := 'Eco';
end;

Function cLogOnServer: ansistring;
Begin
  Result := 'Lsd';
end;

Function cIdleSecsOnServer: ansistring; // = IsS;
Begin
  Result := 'IsS';
End;

Function cNoExistMessage: ansistring; // = ' Does Not Exist'
Begin
  Result := ' Does Not Exist';
end;

Function CLinkClosed: ansistring; // ='|' + 'Closed';
Begin
  Result := '|' + 'Closed'
end;

Function CLinkFree: ansistring; // = '|' + 'Free';
Begin
  Result := '|' + 'Free';
end;

Function CLinkLinked: ansistring; // ='|' + 'Linked';
Begin
  Result := '|' + 'Linked';
end;

Function CRLF: ansistring;
Begin
  Result := #13 + #10;
end;

Function Lf: ansistring;
Begin
  Result := #10;
end;
{$ENDIF}
{$IFDEF FPC}

function SzRecAsString(ASzRec: TTxnSzRecord): ansistring;
begin
  Result := AnsiChar(ASzRec.a) + AnsiChar(ASzRec.b) + AnsiChar(ASzRec.c) +
    AnsiChar(ASzRec.d);
end;

function SzRecFrmChar(aa, ab, ac, ad: AnsiChar): TTxnSzRecord;
begin
  Result.a := Byte(aa);
  Result.b := Byte(ab);
  Result.c := Byte(ac);
  Result.d := Byte(ad);
end;

Function SzRecFrmString(aString: ansistring; AOffset: integer): TTxnSzRecord;
var
  OffSet: integer;
begin
  Result.Sz := 0;
{$IFDEF NextGen}
  OffSet := AOffset;
  if aString.Length < (4 + OffSet) then
    Exit;
{$ELSE}
  OffSet := AOffset + 1;
  if Length(aString) < (4 + OffSet) then
    Exit;
{$ENDIF}
  Result.a := Byte(aString[OffSet]);
  Result.b := Byte(aString[OffSet + 1]);
  Result.c := Byte(aString[OffSet + 2]);
  Result.d := Byte(aString[OffSet + 3]);
end;

{$ELSE}
{ TTxnSzRecord }

function TTxnSzRecord.AsString: ansistring;
begin
  Result := AnsiChar(a) + AnsiChar(b) + AnsiChar(c) + AnsiChar(d);
end;

procedure TTxnSzRecord.FrmChar(aa, ab, ac, ad: AnsiChar);
begin
  a := Byte(aa);
  b := Byte(ab);
  c := Byte(ac);
  d := Byte(ad);
end;

procedure TTxnSzRecord.FrmString(aString: ansistring; AOffset: integer);
var
  OffSet: integer;
begin
  Sz := 0;
{$IFDEF NextGen}
  OffSet := AOffset;
  if aString.Length < (4 + OffSet) then
    Exit;
{$ELSE}
  OffSet := AOffset + 1;
  if Length(aString) < (4 + OffSet) then
    Exit;
{$ENDIF}
  a := Byte(aString[OffSet]);
  b := Byte(aString[OffSet + 1]);
  c := Byte(aString[OffSet + 2]);
  d := Byte(aString[OffSet + 3]);
end;
{$ENDIF}
// { TSmallSzRecord }

// function TSmallSzRecord.AsString: ansistring;
// begin
// Result := AnsiChar(a) + AnsiChar(b);
// end;

procedure Encrypt(ABufferSize: Longword; ABufferPointer: pointer;
  AKeySize: Word; AKeyPointer: pointer);

const
  MaxEnSz = MaxInt;

type
  byte_buffer = record
    one_byte: array [1 .. MaxEnSz] of Byte;
  end;

  buffer_ptr = ^byte_buffer;
var
  i, j: Longword;
{$IFDEF Debug}
  Enc, Dta: array [1 .. 16] of Byte;
{$ENDIF}
begin
  Try
{$IFDEF Debug}
    for i := 1 to 16 do
    Begin
      Dta[i] := buffer_ptr(ABufferPointer)^.one_byte[i];
      Enc[i] := buffer_ptr(AKeyPointer)^.one_byte[i];
    end;
{$ENDIF}
    i := 1;
    j := 1;
    while i <= (ABufferSize) do
    begin
      buffer_ptr(ABufferPointer)^.one_byte[i] :=
        (buffer_ptr(ABufferPointer)^.one_byte[i] xor buffer_ptr(AKeyPointer)
        ^.one_byte[j]);
      // {$EndIf}
      j := j + 1;
      if j > (AKeySize) then
        j := 1;
      i := i + 1;
    end;
{$IFDEF Debug}
    for i := 1 to 16 do
    Begin
      Dta[i] := buffer_ptr(ABufferPointer)^.one_byte[i];
      Enc[i] := buffer_ptr(AKeyPointer)^.one_byte[i];
    end;
{$ENDIF}
  Except
    On E: Exception do
      Raise EExceptionIsComsNotExpected.Create('Encrypt::' + E.Message);
  end;
end;

{ TIsTrackIdTCPConnection }
Var
  GlobalCountOfIDTCPConnections: integer;

constructor TIsTrackIdTCPClientConnection.Create;
begin
  if Assigned(GlobalCountOfComsObjectTypes) then
    GlobalCountOfComsObjectTypes.CountComsTypes(Self, true);
  FStopWatch := TStopWatch.StartNew;
  Inc(GlobalCountOfIDTCPConnections);
  Inherited Create;
  TSingletonObjTimeSpanRecording.RecordObjectOnCreate(Self);
end;

class function TIsTrackIdTCPClientConnection.CurrentConnections: integer;
begin
  Result := GlobalCountOfIDTCPConnections;
end;

destructor TIsTrackIdTCPClientConnection.Destroy;
Var
  SD: String;
begin
  Try
    if Assigned(GlobalCountOfComsObjectTypes) then
      GlobalCountOfComsObjectTypes.CountComsTypes(Self, False);
    Dec(GlobalCountOfIDTCPConnections);
    if GblLogAllChlOpenClose then
    begin
      if FOwnerTCPBase <> nil then
        SD := FOwnerTCPBase.TextID
      else If (Socket <> nil) and (Socket.Binding <> nil) then
        SD := 'Clt Prt:' + IntToStr(Socket.Binding.Port) + ' To ' +
          Socket.Binding.PeerIP + ':' + IntToStr(Socket.Binding.PeerPort)
      else
        SD := 'No Connection';
      ISIndyUtilsException(Self, '#' + 'Closing<' + SD + '> Sessions=' +
        IntToStr(GlobalCountOfIDTCPConnections));
    end;
    if FOwnerTCPBase <> nil then
      if FOwnerTCPBase.FConnection = Self then
        FOwnerTCPBase.FConnection := nil;
  Except
    On E: Exception do
    begin
      ISIndyUtilsException(Self, E, 'Tracked Destroy')
    end;
  End;
  inherited;
  TSingletonObjTimeSpanRecording.RecordObjectLifeTimeOnDestroy(Self,
    FStopWatch.Elapsed);
end;

// procedure TIsTrackIdTCPClientConnection.LogAMessage(AMsg: ansistring);
// begin
// if Assigned(FLogMessage) then
// FLogMessage('Track Indy Client Log (' + IntToStr(CurrentConnections) +
// ')', AMsg)
// else
// ISIndyUtilsException(Self, 'Track Indy Client Log (' +
// IntToStr(CurrentConnections) + ')   :: ' + AMsg);
// end;

{ TReadThread }

constructor TReadThread.Create;
begin
  Try
    FStopWatch.Start;
    Inc(GlobalThreadCount);
    inherited Create(true);
    FreeOnTerminate := False;
    TSingletonObjTimeSpanRecording.RecordObjectOnCreate(Self);
  Except
    on E: Exception do
      ISIndyUtilsException(Self, E.Message);
  End;
end;

destructor TReadThread.Destroy;
begin
  Try
    TSingletonObjTimeSpanRecording.RecordObjectLifeTimeOnDestroy(Self,
      FStopWatch.Elapsed);
    Try
      Dec(GlobalThreadCount);
      if FTCPConnection <> nil then
        FTCPConnection.DropThread(Self);
    Except
      on E: Exception do
        ISIndyUtilsException(Self, E, 'TReadThread.Destroy DropThread');
    End;
    inherited;
  Except
    on E: Exception do
      ISIndyUtilsException(Self, E, 'TReadThread.Destroy');
  End;
end;

procedure TReadThread.Execute;
begin
  try
    Sleep(100); // Short delay to allow create completion
    while not Terminated do
    begin
      if FTCPConnection = nil then
        Terminate
      Else If not FTCPConnection.ReadLoop then
        Terminate
      else
        Sleep(1);
      if GblIndyComsInFinalize then
        Terminate;
    end;

    if FTCPConnection <> nil then
      FTCPConnection.DropThread(Self);
    FTCPConnection := nil;
  Except
    on E: Exception do
    begin
      ISIndyUtilsException(Self, E.Message);
      Terminate;
    end;
  End;
end;

{ TISIndyTCPFullDuplexClient }

function TISIndyTCPFullDuplexClient.AddNoWaitSyncCommand
  (ACommand: TNoWaitRtnThrdData): integer;
begin
  Result := FCurrentQueueOfNWRequests;
  if fReleaseThreads then
    Exit;

  // SetFullDuplex(false); not requires
  // On full Duplex Client Session
  // TISIndyTCPBase.SendTransaction Will SetFullDuplex(false)
  // SetFullDuplex will
  // Wait until readThread Releases
  if DplxWriteNoWaitTryLock then
    Try
      if FNoWaitRtnThrdData = nil then
      begin
        FNoWaitRtnThrdData := ACommand;
        FCurrentQueueOfNWRequests := 1;
      end
      else if FNoWaitRtnThrdData is TNoWaitRtnThrdData then
        FCurrentQueueOfNWRequests := TNoWaitRtnThrdData(FNoWaitRtnThrdData)
          .PushNoWait(ACommand)
      else
        ISIndyUtilsException(Self,
          'FNoWaitRtnThrdData is NOT TNoWaitRtnThrdData')
    finally
      fDplxWriteNoWaitCriticalSectionLock.Release;
    end
  else if FMissed50NoWaitSyncCommand > 1 then
    Dec(FMissed50NoWaitSyncCommand)
  else
  begin
    FMissed50NoWaitSyncCommand := 50;
    ISIndyUtilsException(Self, '#Missed50NoWaitSyncCommand ::' +
      ACommand.FData);
  end;
  Result := FCurrentQueueOfNWRequests;
end;

function TISIndyTCPFullDuplexClient.AnsiTransactionNoWait
  (AAnsiString: ansistring; AResults: TStrings; ARtn: TNoWaitTCPReturn)
  : Boolean;
var
  // ThisCmd:TNoWaitRtnThrdData;
  Trans: ansistring;
  WaitObj: TNoWaitRtnThrdData;
begin
  Result := False;
  Try
    If AAnsiString = '' then
      Exit;
    If not CheckConnection then
      Exit;

    Trans := PackRawString(AAnsiString, FRandomKey{$IFNDEF  SuppressIPMetering}
      , TimeStampMetering);
{$ELSE}
      );
{$ENDIF}
    WaitObj := TNoWaitRtnThrdData.Create(Trans, ARtn, AResults);
    // WaitObj.RawInfo := AAnsiString;
    Result := AddNoWaitSyncCommand(WaitObj) > 0;
  Except

  end;
end;

destructor TISIndyTCPFullDuplexClient.Destroy;
Var
  Count: integer;
begin
  Try
    Try
      fReleaseThreads := true;
      FClosingTcpSocket := true;
      if fDplxWriteNoWaitCriticalSectionLock <> nil then
      begin
        fDplxWriteNoWaitCriticalSectionLock.Acquire;
        Try
          FreeAndNil(FWaiting);
        Finally
          fDplxWriteNoWaitCriticalSectionLock.Release;
        End;
      end;
      Count := 30;
      while (fReadThread <> nil) or (fWriteThread <> nil) do
      Begin
        if fReadThread <> nil then
          if fReadThread.Suspended then
            fReadThread.Resume;
        if fWriteThread <> nil then
          if fWriteThread.Suspended then
            fWriteThread.Resume;

        Dec(Count);
        if Count < 0 then
        Begin
          ApplicationFlagThreadMsg(Self, 'Threads not cleared in Destroy');
          // FreeAndNil(fReadThread);
          // FreeAndNil(fWriteThread);
          fReadThread := nil;
          fWriteThread := nil;
        End
        else
        Begin
          ApplicationProcessMessages;
          Sleep(1000);
        End;
      End;
    Finally
      inherited;
    End;
    // fReadThread.Free;
    // fWriteThread.Free;
    FreeAndNil(fDplxReadCriticalSectionLock);
    FreeAndNil(fDplxWriteNoWaitCriticalSectionLock);
  Except
    on E: Exception do
      ISIndyUtilsException(Self, E, 'TISIndyTCPFullDuplexClient.Destroy');
  End;
end;

function TISIndyTCPFullDuplexClient.DoSimpleDuplexRemoteAction
  (ACommand: ansistring): ansistring;
var
{$IFDEF NextGen}
  SnapName: string;
{$ELSE}
  SnapName: ansistring;
{$ENDIF}
begin
  Result := '';
  SnapName := '';
  if Pos(cRemoteServerDropCoupledSession, ACommand) = 1 then
    Result := DropCoupledSession
  else if Assigned(FCoupledSession) then
    FCoupledSession.FullDuplexDispatch(ACommand, cSimpleRemoteAction)
    // Pass it on tp coupled session
  else if Pos(cRemoteSetServerRelay, ACommand) = 1 then
    Result := SetOngoingConnections(ACommand)
    // Sets up a relay service frm TISIndyTCPFullDuplexClient DoSimpleDuplexRemoteAction
    // RemoteServerRelay#IP#Host Address or IP:Port
  else if Assigned(FOnSimpleDuplexRemoteAction) then
    Result := FOnSimpleDuplexRemoteAction(ACommand, Self)
  else
  begin
    Result := 'No Code For Action::' + ACommand;
    ISIndyUtilsException(Self, 'Sim Rmt: No Code For Action :' + ACommand);
    // LogAMessage(Result);
  end;
end;

function TISIndyTCPFullDuplexClient.DplxWriteNoWaitTryLock: Boolean;
Var
  WaitNo: integer;
begin
  If fDplxWriteNoWaitCriticalSectionLock = nil then
    fDplxWriteNoWaitCriticalSectionLock := TCriticalSection.Create;
  WaitNo := 10;
  Result := False;
  While not Result and (WaitNo > 0) do
  begin
    Result := fDplxWriteNoWaitCriticalSectionLock.TryEnter;
    if Not Result then
    Begin
      Dec(WaitNo);
      if WaitNo < 1 then
        ApplicationFlagThreadMsg(Self, 'No Despatch Lock ' + PortId)
      Else
        Sleep(20);
    End
  end;
end;

function TISIndyTCPFullDuplexClient.DropAllRemoteSessions: Boolean;
// Disconnect a coupled session at remote end
// Pass on the drop to any follow on on the follow on
var
  Rtn, Key, Trans: ansistring;
  Command: ansistring;
  TrnsType: TTCPTransactionTypes;
begin
  Result := False;
  If not CheckConnection then
    Exit;
  Command := cRemoteServerDropCoupledSession;
  Trans := PackTransaction(SimpleRemoteAction(Command),
    FRandomKey{$IFNDEF  SuppressIPMetering}, TimeStampMetering)
{$ELSE}
    )
{$ENDIF};
  SendTransaction(Trans, TrnsType, Key, Rtn);
  if Rtn <> '' then
    Result := not(Pos(ansistring('Fail:'), Trans) = 1);
end;

function TISIndyTCPFullDuplexClient.DropCoupledSession: ansistring;
begin
  Try
    if FCoupledSession <> nil then
    Begin
      if FCoupledSession is TISIndyTCPFullDuplexClient Then
        TISIndyTCPFullDuplexClient(FCoupledSession).DropAllRemoteSessions;

      if FCoupledSession.FCoupledSession = Self then
        if FOwnsCoupledSession then
          FCoupledSession.Free
        Else
          FCoupledSession.FCoupledSession := nil;
    End;
  Except
    On E: Exception do
      ISIndyUtilsException(Self, E, 'DropCoupledSession');
  End;
  FCoupledSession := nil;
end;

procedure TISIndyTCPFullDuplexClient.DropThread(AThread: TThread);
begin
  fReleaseThreads := true;
  if AThread = fReadThread then
    fReadThread := nil
  else if AThread = fWriteThread then
    fWriteThread := nil
  else
  Begin
    ApplicationFlagThreadMsg(Self, 'Unknown Thread in drop Thread');
    Exit;
  End;

  if fReadThread = fWriteThread then // both nil
    try
      if FOffThreadDestroy then
        Destroy;
    Except
      On E: Exception do
      Begin
        fReleaseThreads := true;
        ISIndyUtilsException(Self, E, '#Duplex DropThread');
      End;
    end;
end;

function TISIndyTCPFullDuplexClient.FullDuplexDispatch(AData,
  AKey: ansistring): Boolean;
begin
  if fFDDispFrmWriteThread or (FCoupledSession <> nil) then
  begin
    Result := Inherited;
    fFDDispFrmWriteThread := False;
  end
  else
  Begin
    Result := FullDuplexDispatchNoWait(AData, 11) < 10;
    if Not Result then
      ISIndyUtilsException(Self, '#FullDuplexDispatchNoWait Queue > 9 '
        + PortId);
  End;
end;

function TISIndyTCPFullDuplexClient.FullDuplexDispatchNoWait(AData: ansistring;
  AMaxQueue: integer): integer;
begin
  Result := AMaxQueue;
  if fReleaseThreads then
    Exit;

  If TrySetFullDuplex Then
  Begin
    if DplxWriteNoWaitTryLock then
      Try
        if FWaiting <> nil then
          if AMaxQueue < 0 then // Priority clear queue
          Begin
            FreeAndNil(FWaiting);
            FCurrentQueueOfRequests := 0;
            ApplicationFlagThreadMsg(Self, 'Clear Despatch Queue ' + PortId);
          End
          Else if AMaxQueue > 0 then
            if FCurrentQueueOfRequests > AMaxQueue then
            begin
              FWaiting.Pop(FWaiting).Free;
              Dec(FCurrentQueueOfRequests);
              if FRpt50Pops < 1 then
              Begin
                ISIndyUtilsException(Self, '#Rpt50Pops > AMaxQueue =' +
                  IntToStr(AMaxQueue) + ' Port:' + PortId);
                FRpt50Pops := 50;
              End
              Else
                Dec(FRpt50Pops);
            end;
        if FWaiting = nil then
        begin
          FWaiting := TWaitData.Create(AData);
          FCurrentQueueOfRequests := 1;
        end
        else if AData <> '' then // Not A Poll
          FCurrentQueueOfRequests := FWaiting.Push(AData);
      Finally
        fDplxWriteNoWaitCriticalSectionLock.Release;
      end;
  End;
  Result := FCurrentQueueOfRequests;
end;

// procedure TISIndyTCPFullDuplexClient.LogAMessage(AMsg: String);
// begin
// Try
// inherited;
// if Assigned(FOnLogMsg) then
// For Follow On Sessions
// FOnLogMsg(TextID, AMsg) // must not sync with main thread
// else
// ISIndyUtilsException(Self, TextID + ' >> ' + AMsg);
// Except
// On E: Exception do
// ISIndyUtilsException(Self, E, 'LogAMessage(' + AMsg + ')');
// End;
// end;

function TISIndyTCPFullDuplexClient.MakeTimeStamp: ansistring;
Var
  TimeRec: TTimeRec;
begin
  TimeRec.SetValue(Now);
  Result := TimeRec.TransString;
end;

function TISIndyTCPFullDuplexClient.MessageWaitState: String;
begin
  if fReadThread = nil then
    Result := TextID + 'no thread'
  Else If fReadThread.Suspended then
    Result := TextID + 'Thread Stopped'
  else if fFullDuplex then
    Result := TextID + ' FullDuplex'#13#10
  else
    Result := TextID + ' HalfDuplex'#13#10;
  if FWaiting = nil then
    Result := Result + 'No Wait Data'#13#10;
  if FWaiting = nil then
    Exit;

  Result := Result + FWaiting.FData + #13#10;
  if FWaiting.FNext <> nil then
    Result := Result + FWaiting.FNext.FData + #13#10;
end;

function TISIndyTCPFullDuplexClient.OffThreadDestroy(DoOnDestroyProcess
  : Boolean): Boolean;
// Destroy takes some time as threads need to terminate
// Use OffThreadDestroy to take this process outside main thread
// Happens in Rx or TX threads Destroy
var
  LOnDestroy: TISIndyTCPEvent;
  // OnDisconnect
begin
  Result := False;
  try
    if not DoOnDestroyProcess then
    Begin
      // fOnDisconnect := nil;
      FOnDestroy := nil;
    End;

    if GblLogAllChlOpenClose then
      ApplicationFlagThreadMsg(Self, '#' + 'OffThreadDestroy Enter :' + TextID);

    LOnDestroy := FOnDestroy;
    FOnDestroy := nil;

    if Self = nil then
      Exit;

    if not fReleaseThreads and (fReadThread <> nil) then
      Result := true;
    if Result then
      FOffThreadDestroy := true
    else if GblLogAllChlOpenClose then
      ApplicationFlagThreadMsg(Self, '#' + 'OffThreadDestroy False');

    if Assigned(LOnDestroy) then
      LOnDestroy(Self);
  Except
    On E: Exception do
      ApplicationFlagThreadMsg(Self, E, 'OffThreadDestroy');
  end;
end;

procedure TISIndyTCPFullDuplexClient.ProcessAndFreeNwCommand
  (var ACommand: TWaitData);
Var
  RtnNwData, RtnNwKey: ansistring;
  RtnNwTrans: TTCPTransactionTypes;

begin
  Try
    Try
      if ACommand = nil then
        Exit;
      if not Activate then
      begin
        ISIndyUtilsException(Self, '#No Connection ProcessAndFreeNwCommand');
        FreeAndNil(ACommand);
        Exit;
      end;
      if ACommand is TNoWaitRtnThrdData then
        FCurNwCommand := ACommand as TNoWaitRtnThrdData
      else
      Begin
        ISIndyUtilsException(Self, '#Bad Command ProcessAndFreeNwCommand');
        FreeAndNil(ACommand);
        Exit;
      end;
      if FCurNwCommand <> nil then
        if FCurNwCommand.FData <> '' then
          try
            RtnNwKey := ''; // od csimpleaction
            SendTransaction(ACommand.FData, RtnNwTrans, RtnNwKey, RtnNwData);
{$IFNDEF  SuppressIPMetering}
            if Pos(cIPTimedMetering, FRtnData) > 1 then
              FRtnData := RtnNwData + AddMeteredTimeRecAsString('AST')
            else
{$ENDIF}
              FRtnData := RtnNwData;
            FRtnTrnctType := RtnNwTrans;
            FRtnKey := RtnNwKey;
            if Assigned(FCurNwCommand.fNoWaitRtnLst) or
              Assigned(FCurNwCommand.fNoWaitRtnFunctn) then
              If IsNotMainThread Then
                TThread.Synchronize(nil, SyncReturnDuplxCltNW)
              else
                SyncReturnDuplxCltNW;
            FreeAndNil(ACommand);
          except
            On E: Exception do
              ISIndyUtilsException(Self, E, 'ProcessAndFreeNwCommand');
          end;
      FRtnData := '';
      FRtnList := nil;
    Finally
      FCurNwCommand := nil;
      FreeAndNil(ACommand);
    End;
  except
    On E: Exception do
      ISIndyUtilsException(Self, E, 'ProcessAndFreeNwCommand');
  End;
end;

function TISIndyTCPFullDuplexClient.ProcessNonDuplexIncomingTransaction(Trans,
  Key: ansistring; TrnctType: TTCPTransactionTypes): Boolean;
Var
  Echo, Rtn, RawRtn: ansistring;
begin
  Result := False;
  if (Assigned(FCoupledSession)) and (TrnctType <> SmpAct) then
  Begin
    Result := FCoupledSession.FullDuplexDispatch(Trans, Key);
  End
  else
    case TrnctType of
      EchoTrans:
        Begin
          FLastFullDplxIncoming := FChnlStopWatch.Elapsed;
          Echo := Trans;
          Result := FullDuplexDispatch(Echo, Key);
          if GblLogMsgToGeneralLogl then
            ISIndyUtilsException(Self, 'Echo' + Trans + ' Key:' + Key);
        End;
      SmpAct:
        Begin
          FLastFullDplxIncoming := FChnlStopWatch.Elapsed;
          if FCoupledSession <> nil then
            Result := true;
          Rtn := DoSimpleDuplexRemoteAction(Trans);
          if Rtn <> '' then
          Begin
            Result := FullDuplexDispatch(Rtn, Key);
            if GblLogMsgToGeneralLogl then
              ISIndyUtilsException(Self, Trans + '::' + Rtn);
          End
        End;
      RdFileTrfBlk, MvString:
        Begin
          FLastFullDplxIncoming := FChnlStopWatch.Elapsed;
          Rtn := 'Full Duplex Rx Does not support Key ' + Key;
          Key := cReturnError;
          Result := FullDuplexDispatch(Rtn, Key);
        End;
      MvRawStrm:
        Begin
          FLastFullDplxIncoming := FChnlStopWatch.Elapsed;
          if Assigned(FOnAnsiStringAction) then
          Begin
            Rtn := FOnAnsiStringAction(Trans, Self);
            Result := true;
            // Rtn='' may because either no response is required?? or function does response
          End
          Else
          Begin
            Key := cReturnError;
            Rtn := 'No OnAnsiStringAction Function';
          End;
          if Rtn <> '' then
          Begin
            RawRtn := PackTransaction(Key + Rtn,
              FRandomKey{$IFNDEF  SuppressIPMetering}, TimeStampMetering)
{$ELSE}
              )
{$ENDIF};
            Write(RawRtn);
            Result := true;
          End;
        End;
      FullDuplexMode:
        Begin
          FLastFullDplxIncoming := FChnlStopWatch.Elapsed;
          Result := DoFullDuplexIncomingAction(Trans);
          If Not Result then
          Begin
            Key := cReturnError;
            Rtn := 'No OnFullDuplexIncomingAction Function';
            RawRtn := PackTransaction(Key + Rtn,
              FRandomKey{$IFNDEF  SuppressIPMetering}, TimeStampMetering)
{$ELSE}
              )
{$ENDIF};
            Write(RawRtn);
          End;
        End;
      FlgNull:
        Begin
          FLastFullDplxIncoming := FChnlStopWatch.Elapsed;
          if Assigned(FCoupledSession) then
            FCoupledSession.FullDuplexDispatch('', Key);
          // Forward Null
          Result := true;
        End;
      FlgEmpty:
        Begin
          Result := true; // Do nothing
        End;
    Else
      Key := cReturnError;
    end;

  if Not Result then
  Begin
    Rtn := 'ProcessNonDuplexIncomingTransaction Rtn False Key = ' + Key;
    Key := cReturnError;
    Result := FullDuplexDispatch(Rtn, Key);
    ISIndyUtilsException(Self,
      Trans + ':ProcessNonDuplexIncomingTransaction Rtn False');
  end;

end;

function TISIndyTCPFullDuplexClient.ReadATransactionRecord(var ATrnctType
  : TTCPTransactionTypes; var AKey: ansistring): ansistring;
Var
  LInt: integer;
begin
  LInt := 5;
  While (LInt > 0) and Not fDplxReadCriticalSectionLock.TryEnter Do
  Begin
    Sleep(50);
    Dec(LInt);
  End;
  if LInt < 1 then
  Begin
    ISIndyUtilsException(Self, '# TryReadATrans Lock Fail' +
      IntToStr(FLockCount));
    Result := '';
  end
  Else
    Try
      Inc(FLockCount);
      // Done := false;
      Result := Inherited;
      // while ATrnctType = FullDuplexMode do
      // begin
      // DoFullDuplexIncomingAction(Result); // then
      // Result := Inherited;
      // End;
      { while not Done do
        Case ATrnctType of
        FullDuplexMode:
        Begin
        DoFullDuplexIncomingAction(Result);
        Result := Inherited;
        End;
        FlgNull:
        Result := Inherited;
        Else
        Done := true;
        End; }
    Finally
      fDplxReadCriticalSectionLock.Release;
      Dec(FLockCount);
    End;
end;

function TISIndyTCPFullDuplexClient.ReadLoop: Boolean;
Var
  TrnctType: TTCPTransactionTypes;
  Key: ansistring;
  Data: ansistring;
  ErrorStr: String;
  Socket: TIdIOHandlerSocket;
Const
  IdleMs = 250;
{$IFDEF Debug}
begin
  FIsDebugchnl := Self = GlobalSelectDebugChn;
  if FIsDebugchnl and (GlobalSelectDebugTCP = nil) and Assigned(FConnection)
  then
    GlobalSelectDebugTCP := FConnection;
{$ELSE}
begin
{$ENDIF}
  Try
    if FOffThreadDestroy then
      fReleaseThreads := true;

    Result := False;
    if FConnection = nil then
    Begin
      ISIndyUtilsException(Self, '#ReadLoop No Connection::' + TextID);
      Exit
    End;
    if not LockConnectionSkt(Socket) then
    Begin
      ISIndyUtilsException(Self, '#ReadLoop Not Connected::' + TextID);
      Exit
    End;

    if not fReleaseThreads then
    begin
      if fFullDuplex then
      // need to send to turn on
      Begin
        Try
          Data := ReadATransactionRecord(TrnctType, Key);
{$IFDEF Debug}
          // {$IFDEF NextGen}
          ErrorStr := Data;
          // {$ENDIF}
{$ENDIF}
        Except
          On E: Exception do
          begin
            TrnctType := FlgError;
            ISIndyUtilsException(Self, E, 'Read Data Fail');
            Data := ErrorStr;
          end;
        End;
        Case TrnctType of
          FlgNull:
            Begin
              if GblLogPollActions then
                ISIndyUtilsException(Self, '#FlgNull on ' + TextID);
              FLastFullDplxIncoming := FChnlStopWatch.Elapsed;
              If FCoupledSession <> nil then
                FCoupledSession.FullDuplexDispatch('', '');
              Sleep(1000);
            End;
          FlgError:
            Begin
              if Data <> '' then
              // No Data OK
              Begin
                ISIndyUtilsException(Self, 'Flag Error::{' + Data + '}'
                  + TextID);
                ISIndyUtilsException(Self, '# OffThreadDestroy :: Error'
                  + TextID);
                OffThreadDestroy(true);
                // FreeAndNilDuplexChannel(self);
              End
              else If not RecentData(SpanMult(FPoleInterval, 4)) then
                if FPermHold then
                Begin
                  FLastFullDplxIncoming := FChnlStopWatch.Elapsed;
                  if GblLogPollActions then
                    ISIndyUtilsException(Self,
                      '# No recent data but FPermHold so No OffThreadDestroy');
                End
                else
                begin
                  if GblLogAllChlOpenClose or GblRptTimeoutClear or GblLogPollActions
                  then
                    ApplicationFlagThreadMsg(Self,
                      '# OffThreadDestroy ::If not RecentData(FPoleInterval * 4)');
                  OffThreadDestroy(true);
                end;
              Sleep(IdleMs);
            End;
          FullDuplexMode:
            begin
              FLastFullDplxIncoming := FChnlStopWatch.Elapsed;
              Result := DoFullDuplexIncomingAction(Data);
              if Not Result then
                ISIndyUtilsException(Self, 'FullDuplexMode Data=' + Data);
              Exit;
            end;
        Else
          Begin
            FLastFullDplxIncoming := FChnlStopWatch.Elapsed;
            // is not an error
            ProcessNonDuplexIncomingTransaction(Data, Key, TrnctType);
          End;
        End;
      End
      Else
        Sleep(IdleMs);
      Result := true; // is FFullDuplex
    end;
  Except
    on E: Exception do
    begin
      ApplicationFlagThreadMsg(Self, E, 'Exception in ReadLoop');
      Result := False;
    end;
  End;
End;

class function TISIndyTCPFullDuplexClient.RefValueFromConnectionListValue
  (AListValue: String; out IsFree: Boolean): ansistring;
Var
  Marker: integer;
begin
  // From AllRegisteredConnections and ConnectionStatusText  in IsIndyTCPApplicationServer
  // FRegisteredAs + '|' + 'Closed'
  Marker := Pos(CLinkFree, ansistring(AListValue));
  if Marker > 1 then
    IsFree := true
  Else
  Begin
    IsFree := False;
    Marker := Pos('|', AListValue);
  End;
  if Marker > 1 then
    Result := Copy(AListValue, 0, Marker - 1)
  Else
    Result := AListValue;
end;

function TISIndyTCPFullDuplexClient.ServerConnectionsNoWait(AResults: TStrings;
  ARegThisValue: ansistring; ARtn: TNoWaitTCPReturn): Boolean;
var
  // ThisCmd:TNoWaitRtnThrdData;
  Trans, Cmd: ansistring;
  WaitObj: TNoWaitRtnThrdData;
begin
  Result := False;
  Try
    If AResults = nil then
      Exit;
    If not CheckConnection then
      Exit;

    Cmd := SimpleRemoteAction('RemoteServerConnections#' + ARegThisValue);
    Trans := PackTransaction(Cmd, FRandomKey{$IFNDEF  SuppressIPMetering},
      TimeStampMetering)
{$ELSE}
      )
{$ENDIF};

    WaitObj := TNoWaitRtnThrdData.Create(Trans, ARtn, AResults);
    // WaitObj.RawInfo := Cmd;
    Result := AddNoWaitSyncCommand(WaitObj) > 0;
  Except

  end;
end;

function TISIndyTCPFullDuplexClient.ServerLinkFromConnectionText(AConnectionText
  : string): Boolean;
// Decode  AConnectionText and if it is free call ServerSetLinkConnection
Var
  ref: ansistring;
  IsFree: Boolean;
begin
  ref := RefValueFromConnectionListValue(AConnectionText, IsFree);
  if IsFree then
    Result := ServerSetLinkConnection(ref)
  else
    Result := False;
end;

function TISIndyTCPFullDuplexClient.ServerSetFollowonConnection
  (const AServerName: String; APort: integer): Boolean;
var
  Rtn, Key, Trans: ansistring;
  Command: ansistring;
  TrnsType: TTCPTransactionTypes;
begin
  Result := False;
  If not CheckConnection then
    Exit;
  if AServerName = '' then
    Exit;
  if APort < 1 then
    Exit;

  Command := cRemoteSetServerRelay + cNewIPLink + AServerName + ':' +
    IntToStr(APort);
  Trans := PackTransaction(SimpleRemoteAction(Command),
    FRandomKey{$IFNDEF  SuppressIPMetering}
    , TimeStampMetering)
{$ELSE}
    )
{$ENDIF};
  SendTransaction(Trans, TrnsType, Key, Rtn);
  if Rtn <> '' then
    Result := not(Pos(ansistring('Fail:'), Trans) = 1);
  if Result then
    SetFullDuplex(true);
end;

function TISIndyTCPFullDuplexClient.ServerSetLinkConnection(ALinkThisValue
  : ansistring): Boolean;
// Link to this ALinkThisValue if Advertised on Server
var
  Rtn, Key, Trans: ansistring;
  Command: ansistring;
  TrnsType: TTCPTransactionTypes;
begin
  Result := False;
  If not CheckConnection then
  begin
    ISIndyUtilsException(Self, '#' + 'Exit If not CheckConnection ::' +
      ALinkThisValue);
    Exit;
  end;
  if ALinkThisValue = '' then
    Exit;

  Command := cRemoteSetServerRelay + cServerLink + ALinkThisValue;

  Trans := PackTransaction(SimpleRemoteAction(Command), FRandomKey
{$IFNDEF  SuppressIPMetering}
    , TimeStampMetering);
{$ELSE}
    );
{$ENDIF}
  SendTransaction(Trans, TrnsType, Key, Rtn);
  if Rtn <> '' then
    Result := (Pos(ansistring(' >< '), Rtn) > 0);

  // Response should be textID on server
  if Not Result then
    ISIndyUtilsException(Self, '#' + 'cRemoteSetServerRelay Trn::' + Rtn);

  if Result then
    SetFullDuplex(true)
  else
    ISIndyUtilsException(Self,
      '#' + '!!Failed!! cRemoteSetServerRelay Trn::' + Rtn);;
end;

procedure TISIndyTCPFullDuplexClient.SetFullDuplex(Val: Boolean);
begin
  if fFullDuplex <> Val then
    if fDplxReadCriticalSectionLock <> nil then
    Begin
      Inc(FLockCount);
      fDplxReadCriticalSectionLock.Acquire;
      // Non Full Duplex thread forced to wait till ReadThread Releases it
      try
        if Val then
          if FNoWaitRtnThrdData <> nil then
            Exit;
        fFullDuplex := Val;
      finally
        fDplxReadCriticalSectionLock.Release;
        Dec(FLockCount);
      end;
    End;
end;

function TISIndyTCPFullDuplexClient.SetOngoingConnections
  (AConnectData: ansistring): ansistring;
// Sets up a replay service frm TISIndyTCPFullDuplexClient DoSimpleDuplexRemoteAction
// RemoteServerRelay#IP#Host Address or IP:Port
Var
  Inx, Tst, ConPort: integer;
  NewCon: TISIndyTCPBase;
  Address, PortStr: ansistring;
  WillOwn: Boolean;

begin
  if FCoupledSession <> nil then
    DropCoupledSession;
  Tst := Length(cRemoteSetServerRelay) + 1;
  Result := '';
  if Pos(cRemoteSetServerRelay, AConnectData) <> 1 then
    Exit;
  WillOwn := true;
  NewCon := nil;
  // Inx := Pos(cServerLink, AConnectData);
  // if Inx = Tst then
  // Begin // RemoteServerRelay#SV#Reference From RemoteServerDetails#
  // Address := Copy(AConnectData, Tst + 3, 255);
  // NewCon := Svr.GetRegConnectionFor(Address);
  // End
  // Else
  // Begin
  Inx := Pos(cNewIPLink, AConnectData);
  if Inx = Tst then
    try
      // RemoteServerRelay#IP#Host Address or IP:Port
      Address := Copy(AConnectData, Tst + 3, 255);
      if Address = '' then
        Inx := -1
      else
        Inx := Pos(ansistring(':'), Address);
      if Inx < 6 then
        DropCoupledSession
      else
      Begin
        PortStr := Copy(Address, Inx + 1, 255);
{$IFDEF NextGen}
        Address.Length := Inx - 1;
{$ELSE}
        SetLength(Address, Inx - 1);
{$ENDIF}
        ConPort := StrToIntDef(PortStr, 0);
        if (ConPort > 0) and (Address <> '') then
          NewCon := TISIndyTCPFullDuplexClient.StartAccess(Address, ConPort)
        else
          NewCon := nil;
        // if (NewCon <> nil) then
        // TISIndyTCPFullDuplexClient(NewCon).OnLogMsg := AddLogMessage;
        WillOwn := true;
      End;
    except
      FreeAndNil(NewCon);
    end;
  if NewCon <> nil then
  Begin
    // FCloseOnTimeOut:=False;
    ReadDataWaitDiv5 := 30000;
    if FOwnsCoupledSession then
      FreeAndNil(FCoupledSession);
    FCoupledSession := NewCon;
    if NewCon.FOwnsCoupledSession then
      FreeAndNil(NewCon.FCoupledSession);
    NewCon.FCoupledSession := Self;
    FOwnsCoupledSession := WillOwn;
  End;

  if FCoupledSession <> nil then
    Result := FCoupledSession.TextID
  else
    Result := 'Fail::' + AConnectData;
end;

procedure TISIndyTCPFullDuplexClient.SetSynchronizeResults
  (const Value: Boolean);
begin
  FSynchronizeResults := Value;
end;

constructor TISIndyTCPFullDuplexClient.StartAccess(const AServerName: String;
  APort: integer; ADoAfterConnection: TISIndyTCPEvent = nil);
begin
  // FRpt50Pops:=50;   Report first time Queue exceeded then every 50
  fFullDuplex := False;
  fReleaseThreads := False;
  FPoleInterval := TTimeSpan.FromMinutes(1);
  // one minute
  fDplxReadCriticalSectionLock := TCriticalSection.Create;
  inherited StartAccess(AServerName, APort, ADoAfterConnection);
  // Do After Connection happens in inherited so move to end;
  fReadThread := TReadThread.Create; // Suspended(true);
  fReadThread.FTCPConnection := Self;
  fReadThread.FreeOnTerminate := true;
  fWriteThread := TWriteThread.Create; // Suspended(true);
  fWriteThread.FTCPConnection := Self;
  fWriteThread.FreeOnTerminate := true;
  FCloseOnTimeOut := False;
  ReadDataWaitDiv5 := 200;
  // ms between read actions Makes 5 attempts before Exiting Read Transaction
  // inherited StartAccess(AServerName, APort, ADoAfterConnection);
  FLastFullDplxIncoming := FChnlStopWatch.Elapsed;

  SetFullDuplex(true);
  fReadThread.Start;
  fWriteThread.Start;
end;

procedure TISIndyTCPFullDuplexClient.SyncReturn(AMethod: TThreadMethod);
begin
  if fDplxReadCriticalSectionLock.TryEnter then
    try
      inherited;
    Finally
      fDplxReadCriticalSectionLock.Leave
    End
  Else
    ISIndyUtilsException(Self, '# SyncReturn Lock Fail');
end;

procedure TISIndyTCPFullDuplexClient.SyncReturnDuplxCltNW;
// Specifically for no wait threads - Always Synced in GUI Applications.
begin
  Try
    if FCurNwCommand = nil then
    Begin
      ISIndyUtilsException(Self, '#' + 'No Command in NW Sync Rtn');
      Exit;
    End;
    if IsNotMainThread then
    Begin
      ISIndyUtilsException(Self,
        '#' + 'IsNotMainThread in SyncReturnDuplxCltNW');
      Exit;
    End;

    if Assigned(FCurNwCommand.fNoWaitRtnLst) then
      FCurNwCommand.fNoWaitRtnLst.Text := FRtnData;
    if Assigned(FCurNwCommand.fNoWaitRtnFunctn) then
      FCurNwCommand.fNoWaitRtnFunctn(Self);
    if GlobalTCPLogAllData then
      ISIndyUtilsException(Self,
        '#' + 'Completed SyncReturnDuplxCltNW NoWait Rtn');
    { }
  Except
    On E: Exception do
      ISIndyUtilsException(Self, E, 'Sync#ReturnDuplxCltNW');
  End;
end;

function TISIndyTCPFullDuplexClient.TestTimeStamp(APayload: ansistring;
  Atest: integer): Boolean;
Var
  TstTmStmp: TTimeRec;
begin
  If TstTmStmp.FromTransString(APayload) then
    Result := TstTmStmp.DelayOfLessThan(Atest)
  else
    Result := False;
end;

function TISIndyTCPFullDuplexClient.TrySetFullDuplex: Boolean;
begin
  if not fFullDuplex then
    if fDplxReadCriticalSectionLock <> nil then
      if fDplxReadCriticalSectionLock.TryEnter then
        Try
          if FNoWaitRtnThrdData = nil then
            fFullDuplex := true;
        Finally
          fDplxReadCriticalSectionLock.Release;
        end;

  if not fFullDuplex then
    ISIndyUtilsException(Self, '# TrySetFullDuplex Fail');

  Result := fFullDuplex;
end;

function TISIndyTCPFullDuplexClient.WriteLoop: Boolean;
Var
  // TrnctType: TTCPTransactionTypes;
  // Key: ansistring;
  // Data: ansistring;
  DoPoll: Boolean;
  NxtSend: TWaitData; // TNoWaitRtnThrdData;
{$IFDEF Debug}
  PollLast: TTimeSpan; // used to confirm FNextPoll is updated
  WS1: string;
begin
  if GlobalSelectDebugChn = nil then
    // Assign first channel
    GlobalSelectDebugChn := Self;

  FIsDebugchnl := Self = GlobalSelectDebugChn;
  if FIsDebugchnl and (GlobalSelectDebugTCP = nil) and Assigned(FConnection)
  then
    GlobalSelectDebugTCP := FConnection;
{$ELSE}
begin
{$ENDIF}
  Result := False;
  DoPoll := False;
  if FOffThreadDestroy then
    // Or do we wait till RxLoop Sets fReleaseThreads
    fReleaseThreads := true;

  NxtSend := nil;
  Try
    if fReleaseThreads then
      Result := False
    Else
      Try
        Result := true;
        if FNoWaitRtnThrdData <> nil then
        // Process Simplex commands
        begin // Do No Wait Simplex Stuff
          // SetFullDuplex(false); not required
          // On full Duplex Client Session
          // TISIndyTCPBase.SendTransaction Will SetFullDuplex(false)
          // SetFullDuplex will
          // Wait until ReadThread Releases
          Try
            if DplxWriteNoWaitTryLock then
              try
                NxtSend := FNoWaitRtnThrdData.Pop(FNoWaitRtnThrdData)
                  as TNoWaitRtnThrdData;
                Dec(FCurrentQueueOfNWRequests);
              finally
                fDplxWriteNoWaitCriticalSectionLock.Release;
              end
            Else If FWriteLoopFail50 > 1 then
              Dec(FWriteLoopFail50)
            else
            Begin
              ISIndyUtilsException(Self, '#WriteLoopFail50 FNoWaitRtnThrdData');
              FWriteLoopFail50 := 50;
            end;

            if NxtSend = nil then
              ISIndyUtilsException(Self, '#NxtSimplexSend=nil in WriteLoop')
{$IFDEF Debug}
            else
            begin
              WS1 := BytesToTextString(NxtSend.FData, 30);
              PollLast := FNextPoll;
            end
{$ENDIF};
            ProcessAndFreeNwCommand(NxtSend);
            DoPoll := False;
            if NxtSend <> nil then
              ISIndyUtilsException(Self,
                'NxtSimplexSend<>nil After WriteLoop ProcessAndFreeNwCommand');
            FreeAndNil(NxtSend);
          Finally
            SetFullDuplex(true);
          End;
        end
        else if (FWaiting <> nil) then
        begin
          // Do Duplex Wait List Stuff
          if DplxWriteNoWaitTryLock then
            try
              NxtSend := FWaiting.Pop(FWaiting);
              Dec(FCurrentQueueOfRequests);
            finally
              fDplxWriteNoWaitCriticalSectionLock.Release;
            end
          Else If FWriteLoopFail50 > 1 then
            Dec(FWriteLoopFail50)
          else
          Begin
            ISIndyUtilsException(Self, '#WriteLoopFail50 FWaiting');
            FWriteLoopFail50 := 50;
          end;

          if NxtSend = nil then
            ISIndyUtilsException(Self, '#NxtSend=nil in WriteLoop')
          Else
            Try
{$IFDEF Debug}
              WS1 := BytesToTextString(NxtSend.FData, 30);
{$ENDIF}
              fFDDispFrmWriteThread := true;
              Result := FullDuplexDispatch(NxtSend.FData, cFullDuplexMode);
            Except
              On E: Exception do
                ISIndyUtilsException(Self, E, 'WriteLoop FullDuplexDispatch')
            End;
          FreeAndNil(NxtSend);
          DoPoll := False;
        end
        else
          DoPoll := FPermHold and (FChnlStopWatch.Elapsed > FNextPoll);
{$IFDEF Debug}
        WS1 := WS1 + #13#10'StopWatch =' + FChnlStopWatch.Elapsed.ToString +
          '..NextPoll..' + FNextPoll.ToString;
{$ENDIF}
        if DoPoll then
          if TrySetFullDuplex then
          Begin
            try
              Result := FullDuplexDispatch('', cIdleFlag);
            Except
              On E: Exception do
                ISIndyUtilsException(Self, E, 'WriteLoop TrySetFullDuplex')
            End;
            if GblLogPollActions then
              if Result then
                ISIndyUtilsException(Self, '#Poll Success Write Loop ' + TextID)
              Else
                ISIndyUtilsException(Self, '# Poll Fail WriteLoop ' + TextID);
          End;
        if Result then // if not result then terminate
        Begin
          if fDplxWriteNoWaitCriticalSectionLock = nil then
          Begin
            // ISIndyUtilsException(Self,TextId+'# fDplxWriteNoWaitCriticalSectionLock = nil in loop');
            Sleep(200);
          End
          else if (FWaiting = nil) And (FNoWaitRtnThrdData = nil) then
            Sleep(200)
          else
            Sleep(3);
        End
{$IFDEF Debug}
        Else
          ISIndyUtilsException(Self, '# WriteLoop False'#13#10 + WS1 + #13#10
            + TextID);
{$ELSE}; {$ENDIF}
      Except
        On E: Exception Do
        Begin
          if Not Result then
            ISIndyUtilsException(Self, E, '# No Result Write Loop')
          else if DoPoll then
            ISIndyUtilsException(Self, E, '# DoPoll:')
          else
            ISIndyUtilsException(Self, E, '# NoDoPoll');
          Result := true;
        End;
      End;
{$IFDEF Debug}
    if not fReleaseThreads then
      if PollLast = FNextPoll then
        ISIndyUtilsException(Self, '# WriteLoop PollLast = FNextPoll ' + WS1);
{$ENDIF}
  Except
    On E: Exception Do
    Begin
      ISIndyUtilsException(Self, 'Write Loop:' + E.Message);
      Result := False;
    End;
  End;
end;

{ TWriteThread }

procedure TWriteThread.Execute;
begin
  Try
    Sleep(100); // Short delay to allow create completion
    while not Terminated do
    begin
      if FTCPConnection = nil then
        Terminate
      Else If not FTCPConnection.WriteLoop then
        Terminate;
      if GblIndyComsInFinalize then
        Terminate;
    end;

    if FTCPConnection <> nil then
      FTCPConnection.DropThread(Self);
    FTCPConnection := nil;
  Except
    On E: Exception do
    begin
      ISIndyUtilsException(Self, 'Execute:' + E.Message);
      Terminate;
    end;
  End;
end;

{ TIsMsgBuffer }

procedure TIsMsgBuffer.AddBuffLogMsg(AId, AMsg: String);
begin
  AddBuffMsgStr(AId + ' : ' + AMsg);
end;

procedure TIsMsgBuffer.AddBuffMsgAnsi(AMsg: ansistring);
begin
  AddBuffMsgStr(AMsg);
end;

procedure TIsMsgBuffer.AddBuffMsgStr(AMsg: String);
begin
  If MsgBfrListLockTryAcquire then
    ApplicationFlagThreadMsg(Self, 'No Lock AddBuffMsgStr')
  Else
    try
      FData.Add(AMsg);
    finally
      FMsgBfrListLock.Release;
    end;
end;

constructor TIsMsgBuffer.Create;
begin
  FData := TStringlist.Create;
  FMsgBfrListLock := TCriticalSection.Create;
end;

destructor TIsMsgBuffer.Destroy;
begin
  FData.Free;
  FMsgBfrListLock.Free;
  inherited;
end;

function TIsMsgBuffer.MsgBfrListLockTryAcquire: Boolean;
Var
  Count: integer;
begin
  if FMsgBfrListLock = nil then
    Result := False
  else
    Result := FMsgBfrListLock.TryEnter;

  if Result or (FMsgBfrListLock = nil) then
    Exit;
  Count := 5;

  While (Count > 0) and Not Result do
  begin
    Dec(Count);
    Sleep(100);
    Result := FMsgBfrListLock.TryEnter;
  end;

  if not Result then
    ApplicationFlagThreadMsg(Self, 'No Lock');
end;

function TIsMsgBuffer.MsgToRead(out AMsg: String; AReadLines: integer): Boolean;
begin
  Result := False;
  if (FData = nil) or (FData.Count < 1) then
    Exit;

  Result := true;
  If MsgBfrListLockTryAcquire then
    ApplicationFlagThreadMsg(Self, 'No Lock MsgToRead')
  else
    Try
      if AReadLines < 1 then
      Begin
        AMsg := FData.Text;
        FData.Clear;
      End
      else if AReadLines < FData.Count then
        MsgToRead(AMsg, 0)
      else
      Begin
        AMsg := '';
        While AReadLines > 0 do
        begin
          AMsg := AMsg + FData[0];
          FData.Delete(0);
          Dec(AReadLines);
          If AReadLines > 0 then
            AMsg := AMsg + CRLF;
        end;
      end
    Finally
      FMsgBfrListLock.Release;
    End;

end;

{ TWaitData }

constructor TWaitData.Create(AData: ansistring);
begin
  FStopWatch := TStopWatch.StartNew;
  FWaitOffset := 0;
  // {$IFNDEF  SuppressIPMetering}
  // FCreated := Now;
  // {$ENDIF}
  FData := AData;
  Inc(GlblCountWaitData);
  if GlblCountWaitData > 500 then
    raise Exception.Create('CountWaitData>500');
  TSingletonObjTimeSpanRecording.RecordObjectOnCreate(Self);
end;

destructor TWaitData.Destroy;
begin
  Dec(GlblCountWaitData);
  FNext.Free;
{$IFNDEF  SuppressIPMetering}
  if Length(GlblWaitDataArray) <= FWaitOffset then
    SetLength(GlblWaitDataArray, FWaitOffset + 1);
  GlblWaitDataArray[FWaitOffset].CalAveWaitime(FWaitTime, FLifeTime);
  if (GlblCountWaitData > 5) then
    if FStopWatch.Elapsed.TotalSeconds > 2 then // 2 sec
      ISIndyUtilsException(Self, ' Long Wait # LifeTime ' +
        FormatFloat('###0.000', FStopWatch.Elapsed.TotalSeconds) + 'Seconds');
{$ENDIF}
  inherited;
  TSingletonObjTimeSpanRecording.RecordObjectLifeTimeOnDestroy(Self,
    FStopWatch.Elapsed);
end;

function TWaitData.Pop(var AListHead: TWaitData): TWaitData;
begin
  Result := Self;
  AListHead := FNext;
  FNext := nil;
{$IFNDEF  SuppressIPMetering}
  FWaitTime := FStopWatch.Elapsed.TotalSeconds;
  if FStopWatch.Elapsed.TotalSeconds > 5 then
    // 5 sec
    ISIndyUtilsException(Self, '# Pop ' + FormatFloat('###0.000', FWaitTime) +
      ' Seconds');
{$ENDIF}
end;

function TWaitData.Push(AData: ansistring): integer;
begin
  if FNext = nil then
  begin
    FNext := TWaitData.Create(AData);
    Result := 2;
  end
  else
    Result := FNext.Push(AData) + 1;
end;

class function TWaitData.ReportWaitTimes: String;
Var
  i: integer;
begin
  Result := IntToStr(GlblCountNoWaitReturnThread) + ' Threads and ' +
    IntToStr(GlblCountWaitData) + ' Wait Objects'#13#10;
{$IFNDEF  SuppressIPMetering}
  if Length(GlblWaitDataArray) < 1 then
    Result := Result + 'No Wait Data'#13#10
  else
    for i := 0 to High(GlblWaitDataArray) do
    begin
      case i of
        0:
          Result := Result + #13#10'TWaitData (' +
            IntToStr(GlblWaitDataArray[i].NSamples) + ')'#13#10;
        1:
          Result := Result + #13#10'TNoWaitRtnThrdData(' +
            IntToStr(GlblWaitDataArray[i].NSamples) + ')'#13#10;
      else
        Result := Result + #13#10'TWait?????(' +
          IntToStr(GlblWaitDataArray[i].NSamples) + ')'#13#10;
      end;
      Result := Result + GlblWaitDataArray[i].WaitDataAsText;
    end;
{$ENDIF}
end;

{ TNoWaitReturnThread }

function TNoWaitReturnThread.AddNoWaitCommand
  (ACommand: TNoWaitRtnThrdData): integer;
begin
  Result := FCurrentQueueOfNWReqLength;
  Try
    if Terminated then
    begin
      ACommand.Free;
      Exit;
    end;

    If Not LockTryAcquire then
      ApplicationFlagThreadMsg(Self, 'Unable to lock AddNoWaitCommand')
    Else
      Try
        if FCommands = nil then
        begin
          FCommands := ACommand;
          FCurrentQueueOfNWReqLength := 1;
        end
        else if FCommands is TNoWaitRtnThrdData then
          FCurrentQueueOfNWReqLength := TNoWaitRtnThrdData(FCommands)
            .PushNoWait(ACommand)
        else
          ISIndyUtilsException(Self,
            'AddNoWaitCommand is NOT TNoWaitRtnThrdData');
        FIdleCount := 0;
      finally
        FLock.Release;
      end;
    Result := FCurrentQueueOfNWReqLength;
    Suspended := False;
  Except
    On E: Exception do
      ISIndyUtilsException(Self, E, '# AddNoWaitCommand');
  end;
end;

function TNoWaitReturnThread.ChnlConnectionDetails: String;
begin
  if FTrdTCPClient = nil then
    Result := 'No Connection'
  else
    Result := FTrdTCPClient.TextID;
end;

procedure TNoWaitReturnThread.ChnlTerminating(AObj: TObject);
begin
  Try
    if AObj = FTrdTCPClient then
    Begin
      FTrdTCPClient := nil;
      if GblLogAllChlOpenClose then
        ISIndyUtilsException(Self, TextID + '#Client Thread Closing');
    End
    Else
      ISIndyUtilsException(Self,
        TextID + '#Client Thread Closing but AObj <> FTrdTCPClient');
  Except
    On E: Exception Do
      ISIndyUtilsException(Self, E, 'TNoWaitReturnThread.ChnlTerminating');
  End;
end;

constructor TNoWaitReturnThread.Create(ASrver: String; APort: integer;
  AOnTerminate: TNotifyEvent);
begin
  if Assigned(GlobalCountOfComsObjectTypes) then
    GlobalCountOfComsObjectTypes.CountComsTypes(Self, true);
  Inc(GlblCountNoWaitReturnThread);
  if GlblCountNoWaitReturnThread > 500 then
    raise Exception.Create('CountNoWaitReturnThread count Exceeded');;
  FIdNo := (GlblCountNoWaitReturnThread * 1000000) + Trunc(Frac(Now) * 100000);
  FLock := TCriticalSection.Create;
  inherited Create(true);
  FSrver := ASrver;
  FPort := APort;
  FTrdTCPClient := nil;
  OnTerminate := AOnTerminate;
  FreeOnTerminate := true;
end;

destructor TNoWaitReturnThread.Destroy;
begin
  try
    if Assigned(GlobalCountOfComsObjectTypes) then
      GlobalCountOfComsObjectTypes.CountComsTypes(Self, False);
    if Not Terminated then
      raise EExceptionIsComsNotExpected.Create
        ('TNoWaitReturnThread Expects to be Terminated not Freed');
    if FTrdTCPClient <> nil then
      FTrdTCPClient.OnDestroy := nil;
    FreeAndNil(FCommands);
    FreeAndNil(FTrdTCPClient);
    FreeAndNil(FLock);
    Dec(GlblCountNoWaitReturnThread);
  Except
    On E: Exception do
    begin
      ISIndyUtilsException(Self, E, 'Destroy');
    end;
  end;
  inherited;
end;

procedure TNoWaitReturnThread.Execute;
Var
  LocalCurrentCommand: TNoWaitRtnThrdData;
{$IFDEF Debug}
  IsDebugChl: Boolean;
{$ENDIF}
begin
  while Not Terminated do
    try
      LocalCurrentCommand := nil;
      if TrdTCPClient = nil then
      begin
        ISIndyUtilsException(Self, '# Srv=<' + FSrver + ':' + IntToStr(FPort) +
          '> Failed to open');
        Terminate;
      end
      else
      begin
{$IFDEF Debug}
        IsDebugChl := (TrdTCPClient = nil) and
          (TrdTCPClient = GlobalSelectDebugChn);
{$ENDIF}
        try
          if FCommands = nil then
          begin
            if Not Terminated then
              If PermHold then
                FIdleCount := 30 // 15 Seconds  frm sleep(500);
              else
                FIdleCount := 500;
            // Do not check connection for 250 seconds idle
            if PermHold And (FTrdTCPClient.PollDue) then
              LocalCurrentCommand := TNoWaitRtnThrdData.Create
                (PackTransaction(cIdleFlag,
                FTrdTCPClient.FRandomKey{$IFNDEF  SuppressIPMetering}
                , ThreadTimeStampMetering)
{$ELSE}
                )
{$ENDIF}
                , nil, nil)
            else
              LocalCurrentCommand := nil;
          end
          else
          begin
            If Not LockTryAcquire then
              ApplicationFlagThreadMsg(Self,
                'Unable to lock TNoWaitReturnThread.Execute')
            Else
              try
                LocalCurrentCommand := FCommands.Pop(FCommands)
                  as TNoWaitRtnThrdData;
                FIdleCount := 0;
              finally
                FLock.Release;
              end;
          end;
        Except
          On E: Exception Do
            ISIndyUtilsException(Self, E, 'Execute TrdTCPClient <> nil');
        End;

        Try
          If LocalCurrentCommand <> nil then
            ProcessAndFreeCommand(LocalCurrentCommand);
        Except
          On E: Exception Do
            ISIndyUtilsException(Self, E, 'Execute LocalCurrentCommand <> nil');
        End;
        Try
          if LocalCurrentCommand <> nil then
          Begin
            FreeAndNil(LocalCurrentCommand);
            ISIndyUtilsException(Self, 'Execute Failed to action command');
          End;
        Except
          On E: Exception Do
            ISIndyUtilsException(Self, E,
              'Execute LocalCurrentCommand clean up');
        End;
      end;
      try
        if GblIndyComsInFinalize then
          Terminate;
        While Not Terminated and (FIdleCount > 0) and (FCommands = nil) do
        begin
          Dec(FIdleCount);
          Sleep(500);
          if GblIndyComsInFinalize then
            Terminate;
        end;
        if GblIndyComsInFinalize then
          Terminate;
      Except
        On E: Exception Do
          ISIndyUtilsException(Self, E, 'Execute Idle');
      End;
    Except
      On E: Exception do
      begin
        ISIndyUtilsException(Self, E, 'Execute');
        if GblIndyComsInFinalize then
          Terminate;
      end;
    End;
end;

function TNoWaitReturnThread.GetPermHold: Boolean;
begin
  if FTrdTCPClient <> nil then
    Result := FTrdTCPClient.PermHold
  else
    Result := FPermHold;
end;

function TNoWaitReturnThread.LockTryAcquire: Boolean;
Var
  Count: integer;
begin
  if FLock = nil then
    Result := False
  else
    Result := FLock.TryEnter;
  if Result then
    Exit
  else
  begin
    Count := 5;
    while Not Result and (Count > 0) do
    Begin
      Dec(Count);
      Sleep(100);
      Result := FLock.TryEnter;
    End;

  end;
  if not Result then
    ApplicationFlagThreadMsg(Self, 'FLock Fail');
end;

procedure TNoWaitReturnThread.ProcessAndFreeCommand(var ACommand
  : TNoWaitRtnThrdData);

var
  Resp: ansistring;
  Trn: TTCPTransactionTypes;
  Key: ansistring;

begin
  if ACommand = nil then
    Exit;
  if FTrdTCPClient = nil then
    Exit;

  FThreadActive := true;
  Try
    Try
      If Not LockTryAcquire then
        ApplicationFlagThreadMsg(Self, 'Unable to lock ProcessAndFreeCommand')
      Else
        try
          if not FTrdTCPClient.Activate then
          Begin
            ISIndyUtilsException(Self, '#Failed to Connect ' + FSrver + ':' +
              IntToStr(FPort));
            FreeAndNil(FTrdTCPClient);
            FreeAndNil(ACommand);
            Exit;
          End;

          if not FTrdTCPClient.Active then
          begin
            FreeAndNil(FTrdTCPClient);
          end;
        finally
          FLock.Release;
        end;

      if FTrdTCPClient <> nil then
      begin
        if ACommand <> nil then
          if ACommand.FData <> '' then
            try
              FRtnFunction := ACommand.fNoWaitRtnFunctn;
              FTrdTCPClient.FRtnList := ACommand.fNoWaitRtnLst;
              Key := '';
              // od csimpleaction
              FTrdTCPClient.SendTransaction(ACommand.FData, Trn, Key, Resp);
{$IFNDEF  SuppressIPMetering}
              if Pos(cIPTimedMetering, Resp) > 1 then
                FTrdTCPClient.FRtnData := Resp +
                  AddMeteredTimeRecAsString('ATNW')
              Else
{$ENDIF}
                FTrdTCPClient.FRtnData := Resp;
              FTrdTCPClient.FRtnTrnctType := Trn;
              FTrdTCPClient.FRtnKey := Key;
              if Assigned(FTrdTCPClient.FRtnList) or Assigned(FRtnFunction) then
                If IsNotMainThread Then // always syncs
                  TThread.Synchronize(nil, SyncReturnNW)
                else
                  SyncReturnNW;
              FreeAndNil(ACommand);
            except
              On E: Exception do
                ISIndyUtilsException(Self, E,
                  'ProcessAndFreeCommand >> if ACommand.FData <> '' then');
            end;
        if FTrdTCPClient <> nil then
        Begin
          FTrdTCPClient.FRtnData := '';
          FTrdTCPClient.FRtnList := nil;
        End;
        if ACommand <> nil then
        begin
          ISIndyUtilsException(Self,
            'ProcessAndFreeCommand did not free command');
          ACommand := nil;
        end;
      end;
    except
      On E: Exception do
        ISIndyUtilsException(Self, E,
          'ProcessAndFreeCommand >>> FThreadActive := true');
    End;
  Finally
    FThreadActive := False;
  End;
end;

function TNoWaitReturnThread.ServerConnectionsNoWait(AResults: TStrings;
  ARegThisValue: ansistring; ARtn: TNoWaitTCPReturn): Boolean;
Var
  Trans, Cmd: ansistring;
  NewCommand: TNoWaitRtnThrdData;
begin
  Result := False;
  If Not LockTryAcquire then
    ApplicationFlagThreadMsg(Self, 'Unable to lock ServerConnectionsNoWait')
  Else
    try
      if TrdTCPClient = nil then
        Exit;
      if FTrdTCPClient.Activate then
        try
          Cmd := FTrdTCPClient.SimpleRemoteAction(cRemoteServerConnections +
            ARegThisValue);
          Trans := PackTransaction(Cmd,
            FTrdTCPClient.FRandomKey{$IFNDEF  SuppressIPMetering}
            , ThreadTimeStampMetering)
{$ELSE}
            )
{$ENDIF};

          NewCommand := TNoWaitRtnThrdData.Create(Trans, ARtn, nil);
          NewCommand.fNoWaitRtnFunctn := ARtn;
          NewCommand.fNoWaitRtnLst := AResults;
          // NewCommand.RawInfo := Cmd;

          if NewCommand.IsValid then
            Result := AddNoWaitCommand(NewCommand) > 0
          else
            NewCommand.Free;
        Except
          On E: Exception do
            ISIndyUtilsException(Self, E, '# ServerDetailsNoWait');
        end;
    finally
      FLock.Release;
    end;
end;

function TNoWaitReturnThread.ServerDetailsNoWait
  (ARtn: TNoWaitTCPReturn): Boolean;
Var
  Trans, Cmd: ansistring;
  NewCommand: TNoWaitRtnThrdData;
begin
  Result := False;
  if TrdTCPClient = nil then
    Exit;
  if FTrdTCPClient.Activate then
    try
      Cmd := FTrdTCPClient.SimpleRemoteAction(cRemoteServerDetails);
      Trans := PackTransaction(Cmd,
        FTrdTCPClient.FRandomKey{$IFNDEF  SuppressIPMetering}
        , ThreadTimeStampMetering);
{$ELSE}
        );
{$ENDIF}
      NewCommand := TNoWaitRtnThrdData.Create(Trans, ARtn, nil);
      NewCommand.fNoWaitRtnFunctn := ARtn;
      // NewCommand.RawInfo := Cmd;
      // NewCommand.fNoWaitRtnLst:=AResults;
      Result := AddNoWaitCommand(NewCommand) > 0;
    Except
      On E: Exception do
        ISIndyUtilsException(Self, E, '# ServerDetailsNoWait');
    end;
end;

procedure TNoWaitReturnThread.SetData(ASrver: String; APort: integer);
begin
  if (ASrver = FSrver) and (APort = FPort) then
    Exit;
  If Not LockTryAcquire then
    ApplicationFlagThreadMsg(Self, 'Unable to lock SetData')
  Else
    Try
      FreeAndNil(FCommands);
      FreeAndNil(FTrdTCPClient);
      FSrver := ASrver;
      FPort := APort;
      TrdTCPClient;
    Finally
      FLock.Release;
    End;
end;

procedure TNoWaitReturnThread.SetPermHold(const Value: Boolean);
begin
  FPermHold := Value;
  if FTrdTCPClient <> nil then
    FTrdTCPClient.PermHold := Value;
end;

{$IFNDEF  SuppressIPMetering}

procedure TNoWaitReturnThread.SetThreadTimeStampMetering(const Value: Boolean);
begin
  FThreadTimeStampMetering := Value;
end;
{$ENDIF}

function TNoWaitReturnThread.SimpleActionNoWaitTransaction(ACommand: ansistring;
  ANoWaitRtnLst: TStrings; ARtn: TNoWaitTCPReturn): Boolean;
Var
  Trans, Cmd: ansistring;
  NewCommand: TNoWaitRtnThrdData;
begin
  Result := False;
  if TrdTCPClient = nil then
    Exit;
  if FTrdTCPClient.Activate then
    try
      Cmd := FTrdTCPClient.SimpleRemoteAction(ACommand);
      Trans := PackTransaction(Cmd,
        FTrdTCPClient.FRandomKey{$IFNDEF  SuppressIPMetering}
        , ThreadTimeStampMetering);
{$ELSE}
        );
{$ENDIF}
      NewCommand := TNoWaitRtnThrdData.Create(Trans, ARtn, nil);
      NewCommand.fNoWaitRtnFunctn := ARtn;
      NewCommand.fNoWaitRtnLst := ANoWaitRtnLst;
      // NewCommand.RawInfo := Cmd;
      Result := AddNoWaitCommand(NewCommand) > 0;
    Except
      On E: Exception do
        ISIndyUtilsException(Self, E, 'SimpleActionNoWaitTransaction');
    end;
end;

procedure TNoWaitReturnThread.SyncReturnNW;
// Specifically for no wait threads - Always Synced in GUI Applications.
begin
  Try
    if FTrdTCPClient = nil then
    Begin
      ISIndyUtilsException(Self, '#' + 'No Clientl Sync Rtn');
      Exit;
    End;

    if IsNotMainThread then
    Begin
      ISIndyUtilsException(Self,
        '#' + 'IsNotMainThread in TISIndyTCPClient.TNoWaitReturnThread.SyncReturnNW');
      Exit;
    End;

    if Assigned(FTrdTCPClient.FRtnList) then
      FTrdTCPClient.FRtnList.Text := FTrdTCPClient.FRtnData;
    if Assigned(FRtnFunction) then
      FRtnFunction(FTrdTCPClient);
    if GlobalTCPLogAllData then
      ISIndyUtilsException(Self, '#' + 'Completed Synced NoWait Rtn');
    { }
  Except
    On E: Exception do
      ISIndyUtilsException(Self, E, 'Sync#ReturnNW');
  End;
end;

procedure TNoWaitReturnThread.TerminatedSet;
begin
  FIdleCount := 0;
  inherited;
end;

function TNoWaitReturnThread.TextID: String;
begin
  Try
    if FTrdTCPClient <> nil then
      Result := FTrdTCPClient.TextID
    Else
      Result := FSrver + ':' + IntToStr(FPort) + ' Not Connected';
  Except
    On E: Exception do
      ISIndyUtilsException(Self, E, 'TextId');
  End;
end;

function TNoWaitReturnThread.TrdTCPClient: TISIndyTCPClient;
Var
  KillClient: Boolean;
  s: string;
begin
  Result := nil;
  Try
    If Not LockTryAcquire then
      ApplicationFlagThreadMsg(Self, 'Unable to lock TrdTCPClient')
    Else
      try
        if FTrdTCPClient <> nil then
        begin
          KillClient := (FTrdTCPClient.fServerAddress <> FSrver) or
            (FTrdTCPClient.fServerPort <> FPort);
          if KillClient then
            s := FTrdTCPClient.fServerAddress + '<>' + FSrver + ' Or ' +
              IntToStr(FTrdTCPClient.fServerPort) + ' <> ' + IntToStr(FPort)
          else
            s := '';
          KillClient := KillClient or Not FTrdTCPClient.Activate;
          If KillClient then
          Begin
            s := s + ' Not Active  ';
            ISIndyUtilsException(Self, '#Kill Client ' + s +
              FTrdTCPClient.TextID);
            FTrdTCPClient.FOnDestroy := nil;
            FTrdTCPClient.CloseIsObjGracefully;
            FreeAndNil(FTrdTCPClient);
          End;
          // Else
          // ISIndyUtilsException(Self,'Not Kill Client in '+ FTrdTCPClient.TextID);
        end;

        If FTrdTCPClient = nil then
          if (FSrver <> '') and (FPort > 15) then
            try
              FTrdTCPClient := TISIndyTCPClient.StartAccess(FSrver, FPort);
              FTrdTCPClient.FOnDestroy := ChnlTerminating;
              FTrdTCPClient.PermHold := FPermHold;
              // {$IFNDEF  SuppressIPMetering}
              // FTrdTCPClient.TimeStampMetering := FThreadTimeStampMetering;
              // {$ENDIF}
            Except
              On E: Exception do
              begin
                ISIndyUtilsException(Self, E, 'TrdTCPClient');
                FreeAndNil(FTrdTCPClient);
              end;
            End;
        Result := FTrdTCPClient;
      finally
        FLock.Release;
      end;
  Except
    On E: Exception Do
      ISIndyUtilsException(Self, E, 'TNoWaitReturnThread.TrdTCPClient');
  End;
end;

{ TTimeRec }

function TTimeRec.AsString: string;
begin
  Result := FormatDateTime('yyyy-mmm-dd hh:mm:ss:zz', FDateTime);
end;

function TTimeRec.DelayOfLessThan(ATestMilliSecs: integer;
  ARef: TDateTime): Boolean;
Var
  Delta: Double;
begin
  Delta := DeltaMilliSecs(ARef);
  if Delta < 0 then
    Result := False
  else
    Result := Delta < ATestMilliSecs;
end;

function TTimeRec.DeltaMilliSecs(ARef: TDateTime): Double;
// Timestamp must be in the past if Aref = 0 or earlier than Timestamp use Now
// MilliSeconds
Var
  SecDbl: Double;
  Time, TimeNow: Double;
begin
  Time := FDateTime;
  if Time < 0.1 then
    Result := -1
  Else
  Begin
    if ARef < Time then
      TimeNow := Now // Diff between Timestamp and Now
    else
      TimeNow := ARef; // Diff between Timestamp and Ref Time
    // where Timestamp < RefTime
    Time := TimeNow - FDateTime;
    SecDbl := Time;
    if SecDbl < 0 then
      SecDbl := SecDbl;
    SecDbl := SecDbl * 24 * 60 * 60 * 1000;
    Result := SecDbl;
  End;
end;

function TTimeRec.FromTransString(AData: ansistring): Boolean;
Var
  i, IStrt, IEnd: integer;
{$IFDEF Nextgen}
  SD: string;
{$ENDIF}
begin
  Result := False;
  FDateTime := 0.0;
  IStrt := Pos(cStartTimeStamp, AData);
  if IStrt < 1 then
    Exit;

  IStrt := IStrt + Length(cStartTimeStamp) - 1;
  i := 1;

  IEnd := Pos(cEndTimeStamp, AData);
  if (IEnd - IStrt) = 9 then
  begin
{$IFDEF Nextgen}
    SD := AData;
    Dec(IStrt);
{$ENDIF}
    while i < 9 do
    Begin
      FData[i] := Byte(AData[i + IStrt]);
      Inc(i);
    End;
  end;
  Result := FDateTime > 5;
end;

procedure TTimeRec.SetValue(Val: TDateTime);
begin
  FDateTime := Val;
end;

function TTimeRec.TransString: ansistring;
begin
  Result := cStartTimeStamp + AnsiChar(FData[1]) + AnsiChar(FData[2]) +
    AnsiChar(FData[3]) + AnsiChar(FData[4]) + AnsiChar(FData[5]) +
    AnsiChar(FData[6]) + AnsiChar(FData[7]) + AnsiChar(FData[8]) +
    cEndTimeStamp;
end;

Function SpanMult(ATSpan: TTimeSpan; AMultBy: integer): TTimeSpan;
Begin
  Result := TTimeSpan.Create(ATSpan.Ticks * AMultBy);
End;

Function GlobalUsageCounts: string;
Var
  Msg: string;
Begin
  Msg := IntToStr(GlobalThreadCount) + ' TCP Threads' + CRLF;
  Msg := Msg + IntToStr(GCountOfConnections) + ' TCP Objects' + CRLF;
  Msg := Msg + IntToStr(GlblCountNoWaitReturnThread) +
    ' No Wait Threads' + CRLF;
  Msg := Msg + IntToStr(GlblCountWaitData) + ' No Wait Data Blocks' + CRLF;
  if GlobalContextCount > 0 then
    Msg := Msg + IntToStr(GlobalContextCount) + 'Server Context Counts ' + CRLF
      + IntToStr(GlobalContextCount);

  Result := Msg + ' at ' + FormatDateTime('hh:nn:ss', Now) + CRLF;
End;

Procedure GblIndyComsObjectFinalize;
Var
  CWait: integer;
  Msg: string;
  LogFin: TLogFile;
Begin
  if GblIndyComsInFinalize then
    Exit;

  GblIndyComsInFinalize := true;
  GLogISIndyUtilsException := False;
  // Stop finalization creating new ExceptLog
  ApplicationFlagThreadMsg('GblIndyComsObjectFinalize');
  if ExceptLog <> nil then
    ExceptLog.LogALine(LogDateStamp + ' in GblIndyComsObjectFinalize');
  FinalizeLogging;

  LogFin := TLogFile.Create(ExceptionLogName, true, 5000000, true, False);
  Try
    Try
{$IFDEF Debug}
      CWait := 1;
{$ELSE}
      CWait := 2;

{$ENDIF}
      LogFin.LogALine('In Finalization Logging Thread =' +
        IntToStr(TThread.CurrentThread.ThreadID));
      Msg := GlobalUsageCounts;

      LogFin.LogALine('Finalization ' + CRLF + Msg);

      if GCountOfConnections > 0 then
        Sleep(5000);
      // give it time to close gracefully

      if GCountOfConnections > 0 then
      Begin
        LogFin.LogALine(IntToStr(GCountOfConnections) +
          ' TCP Objects Created but not Destroyed');
        while ((GCountOfConnections > 0) or (GlobalThreadCount > 0)) And
          (CWait > 0) do
        begin
          Msg := IntToStr(GlobalThreadCount) + ' TCP Threads left' + CRLF +
            IntToStr(GCountOfConnections) + ' TCP Objects left' + CRLF +
            ' 5 Seconds later';
          LogFin.LogALine('#Finalization' + CRLF + Msg);
          Sleep(5000);
          LogFin.LogALine(IntToStr(GCountOfConnections) +
            'TCP Objects left 5 seconds later');
          if (GlobalThreadCount > 0) then
            LogFin.LogALine(IntToStr(GlobalThreadCount) +
              'TCP Threads left 5 seconds later');
          Dec(CWait);
        end;
      End;

      LogFin.LogALine(IntToStr(GCountOfHistoricalCons) +
        'Total TCP Objects Created');
      if GCountOfConnections < 1 then
        LogFin.LogALine('All TCP Objects Destroyed')
      Else
        LogFin.LogALine(IntToStr(GCountOfConnections) +
          ' TCP Objects Created but not Destroyed');
      if GlobalThreadCount > 0 then
        LogFin.LogALine(IntToStr(GlobalThreadCount) +
          'TCP Threads Created but not Destroyed');
      Msg := GlobalUsageCounts;
      LogFin.LogALine('#Finalization ' + CRLF + Msg);
    Except
      on E: Exception do
        LogFin.LogALine('Finalization Exception =' + E.Message);
    End;
    // GCountOfConnections := 0;
  Finally
    LogFin.Free;
  End;
End;

Var
  BadActorLog:TLogFile=nil;

Procedure GlobalReportBadActor(ASrv:TObject; AText:String);
var
  FileName,LogText:String;
Begin
 if BadActorLog=nil then
   if Not GblIndyComsInFinalize then
      Begin
        FileName:=ExceptionLogName;
        FileName:=ChangeFileExt(FileName,'_BadAct.Text');
        BadActorLog:=TLogFile.Create(FileName,True,100000,True,True);
        BadActorLog.LogALine('#Start Log');
      End;
 LogText:=AText;
 if ASrv is TObject then
    LogText:='Srv is '+(ASrv as TObject).ClassName+'   '+LogText;

 if BadActorLog<>nil then
   BadActorLog.LogALine(LogText);
End;



{ TNoWaitRtnThrdData }

constructor TNoWaitRtnThrdData.Create(ACommand: ansistring;
  ARtn: TNoWaitTCPReturn; ANoWaitRtnLst: TStrings);
begin
  Inherited Create(ACommand);
  FWaitOffset := 1;
  fNoWaitRtnFunctn := ARtn;
  fNoWaitRtnLst := ANoWaitRtnLst;
end;

function TNoWaitRtnThrdData.IsValid: Boolean;
begin
  Result := Assigned(fNoWaitRtnFunctn) or (fNoWaitRtnLst <> nil);
end;

function TNoWaitRtnThrdData.Push(AData: ansistring): integer;
begin
  raise Exception.Create('TNoWaitRtnThrdData.Push is illegal');
end;

function TNoWaitRtnThrdData.PushNoWait(ACommand: TNoWaitRtnThrdData): integer;
begin
  Result := 0;
  if ACommand.FNext <> nil then
    raise Exception.Create('TNoWaitRtnThrdData.PushNoWait bad Command');
  if FNext = nil then
  begin
    FNext := ACommand;
    Result := 2;
  end
  else if FNext is TNoWaitRtnThrdData then
    Result := TNoWaitRtnThrdData(FNext).PushNoWait(ACommand) + 1;
end;

{ TWaitSecondsData }

procedure TWaitSecondsData.CalAveWaitime(AWait, ALife: Double);
begin
  Inc(NSamples);
  if AWait > MaxWaitSecs then
    MaxWaitSecs := AWait;
  if ALife > MaxLifeSecs then
    MaxLifeSecs := ALife;
  if (AWait < MinWaitSecs) or (MinWaitSecs < 0.0000000001) then
    MinWaitSecs := AWait;
  if (ALife < MinLifeSecs) or (MinLifeSecs < 0.0000000001) then
    MinLifeSecs := ALife;
  CalNewDoubleAverageAndSumOfSquares(AWait, RunningAverageWaitSecs,
    SumOfSquares, NSamples);
  CalNewDoubleAverageAndSumOfSquares(ALife, RunningAverageLifeSecs,
    SumOfSquaresLife, NSamples);
end;

function TWaitSecondsData.WaitDataAsText: String;
Var
  SdW, SdL: Double;
begin
  SdW := CalDoubleStdDevFromSumOfSquares(SumOfSquares, NSamples);
  SdL := CalDoubleStdDevFromSumOfSquares(SumOfSquaresLife, NSamples);
  Result := 'Ave Wait Time ' + FormatFloat('###0.000 Seconds',
    RunningAverageWaitSecs) + ' Max' + FormatFloat('(0.000)', MaxWaitSecs) +
    ' Min' + FormatFloat('(0.0000000000)', MinWaitSecs) + ' SD' +
    FormatFloat('(0.0000000000)', SdW) + #13#10'Ave Life Time ' +
    FormatFloat('###0.000 Seconds', RunningAverageLifeSecs) + ' Max' +
    FormatFloat('(0.000)', MaxLifeSecs) + ' Min' + FormatFloat('(0.0000000000)',
    MinLifeSecs) + ' SD' + FormatFloat('(0.0000000000)', SdL) + #13#10;
end;

{$IFNDEF  SuppressIPMetering}
{ TMeterRecWithFlag }
// https://docwiki.embarcadero.com/Libraries/Florence/en/System.SysUtils.Format#Properties

function TMeterRecWithFlag.LoadFromTimeStampData(AData: ansistring): Boolean;
begin
  Result := TimeRec.FromTransString(AData);
  if Result then
  Begin
    Flag := Copy(AData, ZSISCopyOffset, Pos(cStartTimeStamp, AData) - 1);
  End;
end;

function TMeterRecWithFlag.TimeAgoAsText(ARef: TDateTime): String;
begin
  case Length(Flag) of
    0:
      Result := '        ';
    1:
      Result := '       ' + Flag;
    2:
      Result := '      ' + Flag;
    3:
      Result := '     ' + Flag;
    4:
      Result := '    ' + Flag;
    5:
      Result := '   ' + Flag;
    6:
      Result := '  ' + Flag;
    7:
      Result := ' ' + Flag;
    8:
      Result := '' + Flag;
  else
    Result := Flag;
  end;

  Result := Result + '  ' + FormatFloat('0.00', TimeRec.DeltaMilliSecs(ARef)) +
    ' millisecs';
end;
{$ENDIF}

Initialization

// Set in inititalize
cDuplexInactiveTime := TTimeSpan.FromMinutes(5); // 5 minutes
{$IFDEF FPC}
c30SecondsDateTime := 30 / 24 / 60 / 60;
{$ELSE}
c30SecondsDateTime := TTimeSpan.FromSeconds(30);
{$ENDIF}
// = 0.5 / 24 / 60; // 30 Seconds
cStart80TransactionAllowence := TTimeSpan.FromMilliseconds(5);
// 1 / 24 / 60 / 60 / 200; // 5msec

{$IFDEF NextGen}
{$IFNDEF  SuppressIPMetering}
cIPTimedMetering := 'IPTimedMetering#';
{$ENDIF}
cRemoteResetServer := 'RemoteResetServer#';
cRemoteServerDetails := 'RemoteServerDetails#';
cRemoteServerDropCoupledSession := 'RemoteServerDropCoupledSession#';
cRemoteServerConnections := 'RemoteServerConnections#';
cRemoteSetServerRelay := 'RemoteServerRelay#';
cRemoteResetServer := 'RemoteResetServer#';
cRecoverRemoteFile := 'RecoverRemoteFile';
cRemoteFileSize := 'RemoteFileSize';
cPutRemoteFile := 'PutRemoteFile';
cRemoteForceClose := 'RemoteForceClose';
cRemoteListAvailableFiles := 'RemoteFilesAvailable#';

cServerLink := 'SV#';
cNewIPLink := 'IP#';
cStartTimeStamp := 'TStamp#';
cEndTimeStamp := 'ETStamp#';
{$ENDIF}

Finalization

FreeAndNil(BadActorLog);
GblIndyComsObjectFinalize;

end.
