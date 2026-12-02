program PrototypeWindowsOnlyDummyImagesForAppSrvr;

uses
  System.StartUpCopy,
  FMX.Forms,
  CommsDemoCommonValues in '..\CommsDemoCommonValues.pas',
  FmDummyCammeraImages in '..\FmDummyCammeraImages.pas' {FmDummyCamerraForTestingSrvr};

{$R *.res}

begin
  Application.Initialize;
  Application.CreateForm(TFmDummyCamerraForTestingSrvr, FmDummyCamerraForTestingSrvr);
  Application.Run;
end.
