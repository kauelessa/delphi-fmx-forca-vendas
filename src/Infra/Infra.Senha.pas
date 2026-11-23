unit Infra.Senha;

{
  Senha para o login offline. O aparelho nunca guarda a senha: guarda o
  PBKDF2-HMAC-SHA256 dela (sal aleatório de 16 bytes, 100 000 iterações),
  o que torna caro testar senhas mesmo com o banco copiado do celular.

  O HMAC é feito à mão com o estado do SHA-256 já carregado com a chave
  (ipad/opad): cada iteração só copia o registro e processa 32 bytes. Com
  THashSHA2.GetHMACAsBytes direto, 100 mil iterações levam alguns segundos
  num celular.
}

interface

uses
  System.SysUtils, Model.Sessao;

const
  ITERACOES_SENHA = 100000;

function Pbkdf2Sha256(const ASenha: string; const ASal: TBytes; AIteracoes, ATamanho: Integer): TBytes;
function GerarSal: TBytes;
function BytesAleatorios(AQuantidade: Integer): TBytes;
function HashSenha(const ASenha: string; const ASal: TBytes; AIteracoes: Integer): TBytes;
/// Comparação em tempo constante com o hash da sessão.
function ConfereSenha(const ASenha: string; ASessao: TSessaoLocal): Boolean;

implementation

uses
  System.Hash, System.Classes
  {$IFDEF MSWINDOWS}, Winapi.Windows{$ENDIF};

{$IFDEF MSWINDOWS}
function BCryptGenRandom(hAlgorithm: Pointer; pbBuffer: PByte; cbBuffer: ULONG; dwFlags: ULONG): Integer; stdcall;
  external 'bcrypt.dll';
const
  BCRYPT_USE_SYSTEM_PREFERRED_RNG = $00000002;
{$ENDIF}

function BytesAleatorios(AQuantidade: Integer): TBytes;
{$IFNDEF MSWINDOWS}
var
  LArquivo: TFileStream;
{$ENDIF}
begin
  SetLength(Result, AQuantidade);
  if AQuantidade = 0 then
    Exit;
{$IFDEF MSWINDOWS}
  if BCryptGenRandom(nil, @Result[0], AQuantidade, BCRYPT_USE_SYSTEM_PREFERRED_RNG) <> 0 then
    raise Exception.Create('Não foi possível gerar bytes aleatórios.');
{$ELSE}
  LArquivo := TFileStream.Create('/dev/urandom', fmOpenRead or fmShareDenyNone);
  try
    LArquivo.ReadBuffer(Result[0], AQuantidade);
  finally
    LArquivo.Free;
  end;
{$ENDIF}
end;

function GerarSal: TBytes;
begin
  Result := BytesAleatorios(16);
end;

function Pbkdf2Sha256(const ASenha: string; const ASal: TBytes; AIteracoes, ATamanho: Integer): TBytes;
const
  BLOCO = 64; // tamanho do bloco do SHA-256
  SAIDA = 32;
var
  LChave, LIpad, LOpad, LU, LT, LBlocoSal: TBytes;
  LInterno, LExterno, H: THashSHA2;
  I, J, K, LBlocos, LPos: Integer;

  function Hmac(const AMensagem: TBytes): TBytes;
  begin
    H := LInterno;       // copia o estado já com a chave xor ipad
    H.Update(AMensagem);
    LU := H.HashAsBytes;
    H := LExterno;
    H.Update(LU);
    Result := H.HashAsBytes;
  end;

begin
  LChave := TEncoding.UTF8.GetBytes(ASenha);
  if Length(LChave) > BLOCO then
    LChave := THashSHA2.GetHashBytes(TEncoding.UTF8.GetString(LChave));
  SetLength(LChave, BLOCO); // completa com zeros
  SetLength(LIpad, BLOCO);
  SetLength(LOpad, BLOCO);
  for I := 0 to BLOCO - 1 do
  begin
    LIpad[I] := LChave[I] xor $36;
    LOpad[I] := LChave[I] xor $5C;
  end;
  LInterno := THashSHA2.Create(THashSHA2.TSHA2Version.SHA256);
  LInterno.Update(LIpad);
  LExterno := THashSHA2.Create(THashSHA2.TSHA2Version.SHA256);
  LExterno.Update(LOpad);

  SetLength(Result, ATamanho);
  LBlocos := (ATamanho + SAIDA - 1) div SAIDA;
  LPos := 0;
  for I := 1 to LBlocos do
  begin
    // U1 = HMAC(senha, sal || INT_32_BE(i))
    LBlocoSal := Copy(ASal) + [Byte(I shr 24), Byte(I shr 16), Byte(I shr 8), Byte(I)];
    LU := Hmac(LBlocoSal);
    LT := Copy(LU);
    for J := 2 to AIteracoes do
    begin
      LU := Hmac(LU);
      for K := 0 to SAIDA - 1 do
        LT[K] := LT[K] xor LU[K];
    end;
    for K := 0 to SAIDA - 1 do
      if LPos + K < ATamanho then
        Result[LPos + K] := LT[K];
    Inc(LPos, SAIDA);
  end;
end;

function HashSenha(const ASenha: string; const ASal: TBytes; AIteracoes: Integer): TBytes;
begin
  Result := Pbkdf2Sha256(ASenha, ASal, AIteracoes, 32);
end;

function ConfereSenha(const ASenha: string; ASessao: TSessaoLocal): Boolean;
var
  LHash: TBytes;
  I: Integer;
  LDiferenca: Byte;
begin
  if (ASessao = nil) or (ASenha = '') then
    Exit(False);
  LHash := HashSenha(ASenha, ASessao.Sal, ASessao.Iteracoes);
  if Length(LHash) <> Length(ASessao.HashSenha) then
    Exit(False);
  LDiferenca := 0;
  for I := 0 to High(LHash) do
    LDiferenca := LDiferenca or (LHash[I] xor ASessao.HashSenha[I]);
  Result := LDiferenca = 0;
end;

end.
