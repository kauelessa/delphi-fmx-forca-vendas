unit Test.Assinatura;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestAssinatura = class
  public
    [Test]
    procedure Assinatura_Vazia_SemTracos;
    [Test]
    procedure Assinatura_SoUmToque_ContinuaVazia;
    [Test]
    procedure Assinatura_Limpar_VoltaAVazia;
    [Test]
    procedure Assinatura_Vazia_PngVazio;
    [Test]
    procedure Assinatura_ComPng_GeraPngValido;
  end;

implementation

uses
  System.SysUtils, System.Types, System.Classes, System.UITypes, FMX.Graphics, Comp.Assinatura;

function NovaAssinatura: TAssinatura;
begin
  Result := TAssinatura.Create(nil);
  Result.SetBounds(0, 0, 300, 120);
end;

procedure TTestAssinatura.Assinatura_Vazia_SemTracos;
var
  A: TAssinatura;
begin
  A := NovaAssinatura;
  try
    Assert.IsTrue(A.Vazia);
  finally
    A.Free;
  end;
end;

procedure TTestAssinatura.Assinatura_SoUmToque_ContinuaVazia;
var
  A: TAssinatura;
begin
  A := NovaAssinatura;
  try
    A.IniciarTraco(PointF(10, 10));
    Assert.IsTrue(A.Vazia, 'toque sem arrastar não é assinatura');
    A.EstenderTraco(PointF(40, 30));
    Assert.IsFalse(A.Vazia);
  finally
    A.Free;
  end;
end;

procedure TTestAssinatura.Assinatura_Limpar_VoltaAVazia;
var
  A: TAssinatura;
begin
  A := NovaAssinatura;
  try
    A.IniciarTraco(PointF(10, 10));
    A.EstenderTraco(PointF(40, 30));
    A.Limpar;
    Assert.IsTrue(A.Vazia);
  finally
    A.Free;
  end;
end;

procedure TTestAssinatura.Assinatura_Vazia_PngVazio;
var
  A: TAssinatura;
begin
  A := NovaAssinatura;
  try
    Assert.AreEqual(0, Integer(Length(A.ComoPng(600, 240))));
  finally
    A.Free;
  end;
end;

procedure TTestAssinatura.Assinatura_ComPng_GeraPngValido;
var
  A: TAssinatura;
  LPng: TBytes;
  LStream: TBytesStream;
  LBmp: TBitmap;
  LDados: TBitmapData;
  X, Y: Integer;
  LTinta: Boolean;
begin
  A := NovaAssinatura;
  try
    // dois traços
    A.IniciarTraco(PointF(10, 60));
    A.EstenderTraco(PointF(100, 20));
    A.EstenderTraco(PointF(150, 90));
    A.IniciarTraco(PointF(180, 30));
    A.EstenderTraco(PointF(290, 100));
    LPng := A.ComoPng(600, 240);
  finally
    A.Free;
  end;

  Assert.IsTrue(Length(LPng) > 8);
  Assert.AreEqual($89, Integer(LPng[0]));
  Assert.AreEqual(Ord('P'), Integer(LPng[1]));
  Assert.AreEqual(Ord('N'), Integer(LPng[2]));
  Assert.AreEqual(Ord('G'), Integer(LPng[3]));

  LStream := TBytesStream.Create(LPng);
  LBmp := TBitmap.Create;
  try
    LBmp.LoadFromStream(LStream);
    Assert.AreEqual(600, LBmp.Width);
    Assert.AreEqual(240, LBmp.Height);
    // os traços foram desenhados: tem pixel escuro no fundo branco
    LTinta := False;
    Assert.IsTrue(LBmp.Map(TMapAccess.Read, LDados));
    try
      for Y := 0 to LBmp.Height - 1 do
      begin
        for X := 0 to LBmp.Width - 1 do
          if TAlphaColorRec(LDados.GetPixel(X, Y)).R < 128 then
          begin
            LTinta := True;
            Break;
          end;
        if LTinta then
          Break;
      end;
    finally
      LBmp.Unmap(LDados);
    end;
    Assert.IsTrue(LTinta, 'PNG sem os traços');
  finally
    LBmp.Free;
    LStream.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestAssinatura);

end.
