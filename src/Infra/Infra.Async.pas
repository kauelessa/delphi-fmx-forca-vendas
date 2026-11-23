unit Infra.Async;

// Roda AAcao numa thread do pool e devolve na thread da tela: ASucesso, ou AErro com a mensagem
// e a classe da exceção (a exceção em si some com a thread).

interface

uses
  System.SysUtils;

type
  TErroAsync = record
    Mensagem: string;
    Classe: ExceptClass;
  end;

procedure ExecutarAsync(const AAcao: TProc; const ASucesso: TProc; const AErro: TProc<TErroAsync>);

implementation

uses
  System.Classes, System.Threading;

procedure ExecutarAsync(const AAcao: TProc; const ASucesso: TProc; const AErro: TProc<TErroAsync>);
begin
  TTask.Run(
    procedure
    var
      LErro: TErroAsync;
      LFalhou: Boolean;
    begin
      LFalhou := False;
      try
        AAcao();
      except
        on E: Exception do
        begin
          LFalhou := True;
          LErro.Mensagem := E.Message;
          LErro.Classe := ExceptClass(E.ClassType);
        end;
      end;
      TThread.Queue(nil,
        procedure
        begin
          if LFalhou then
          begin
            if Assigned(AErro) then
              AErro(LErro);
          end
          else if Assigned(ASucesso) then
            ASucesso();
        end);
    end);
end;

end.
