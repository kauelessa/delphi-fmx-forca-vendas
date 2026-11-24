unit Infra.Plataforma.Android;

{
  Plataforma no Android.

  Cofre do refresh token: par RSA 2048 no Android Keystore (alias forcavendas_refresh_v2).
  - Cifrar usa a chave PÚBLICA: a API troca o refresh a cada renovação e o novo precisa
    ser guardado na hora, no meio do uso.
  - Decifrar usa a chave PRIVADA, só depois de uma biometria forte confirmada no diálogo
    do FMX (a porta do app). A chave NÃO exige autenticação do usuário no Keystore: o
    TBiometricAuth do FMX autentica sem CryptoObject e o token dele não vale para uma
    chave com setUserAuthenticationRequired (KEY_USER_NOT_AUTHENTICATED, visto num Xiaomi
    com Android 15). Exigir a digital na própria chave pede BiometricPrompt com
    CryptoObject por JNI (TODO).
  A chave nunca sai do hardware do aparelho; o banco só tem o texto cifrado.

  O resto: biometria pelo TBiometricAuth do FMX, PDF e rota por Intent (o PDF passa
  pelo FileProvider do "Secure File Sharing"), leitor de código pela tela da câmera
  (View.LeitorCodigo se registra em AbrirLeitorCamera).
}

interface

{$IFDEF ANDROID}
uses
  System.SysUtils, Infra.Plataforma;

var
  /// Preenchido por View.LeitorCodigo: abre a câmera e devolve o texto lido ('' = cancelado).
  AbrirLeitorCamera: TProc<TProc<string>>;

function PlataformaAndroid: TPlataforma;
{$ENDIF}

implementation

{$IFDEF ANDROID}
uses
  System.Classes, FMX.BiometricAuth, Androidapi.JNIBridge, Androidapi.JNI.JavaTypes, Androidapi.JNI.Java.Security,
  Androidapi.JNI.GraphicsContentViewText, Androidapi.JNI.Net, Androidapi.JNI.Os, Androidapi.Helpers,
  Infra.Localizacao, Infra.Android.Keystore;

const
  ALIAS = 'forcavendas_refresh_v2';
  ALIAS_ANTIGO = 'forcavendas_refresh'; // exigia digital na chave (não funcionou); apagado ao esquecer
  TRANSFORMACAO = 'RSA/ECB/OAEPWithSHA-256AndMGF1Padding';

type
  TCofreKeystore = class(TInterfacedObject, ICofreSegredos)
  private
    FBiometria: TBiometricAuth;
    FSucesso: TProc;
    FFalha: TProc<TFalhaCofre>;
    function Keystore: JKeyStore;
    procedure GarantirChave;
    procedure BiometriaOk(Sender: TObject);
    procedure BiometriaFalhou(Sender: TObject; const AMotivo: TBiometricFailReason; const AMensagem: string);
  public
    constructor Create;
    destructor Destroy; override;
    function Disponivel: Boolean;
    function ExigeBiometria: Boolean;
    function Guardar(const ASegredo: string): TBytes;
    procedure Abrir(const ACifrado: TBytes; const ASucesso: TProc<string>; const AFalha: TProc<TFalhaCofre>);
    procedure Esquecer;
  end;

  TBiometriaAndroid = class(TInterfacedObject, IBiometria)
  private
    FBiometria: TBiometricAuth;
  public
    constructor Create;
    destructor Destroy; override;
    function Disponivel: Boolean;
  end;

  TLeitorAndroid = class(TInterfacedObject, ILeitorCodigo)
    function Disponivel: Boolean;
    procedure Ler(const ACallback: TProc<string>);
  end;

  TArquivosAndroid = class(TInterfacedObject, IAbrirArquivo)
    procedure AbrirPdf(const AArquivo: string);
    procedure Compartilhar(const AArquivo: string);
    procedure AbrirRota(ALatitude, ALongitude: Double);
    function TemCamera: Boolean;
  end;

function ParaJava(const ABytes: TBytes): TJavaArray<Byte>;
begin
  Result := TJavaArray<Byte>.Create(Length(ABytes));
  if Length(ABytes) > 0 then
    Move(ABytes[0], Result.Data^, Length(ABytes));
end;

function DoJava(const AArray: TJavaArray<Byte>): TBytes;
begin
  SetLength(Result, AArray.Length);
  if AArray.Length > 0 then
    Move(AArray.Data^, Result[0], AArray.Length);
end;

function ListaJava(const ATexto: string): TJavaObjectArray<JString>;
begin
  Result := TJavaObjectArray<JString>.Create(1);
  Result.Items[0] := StringToJString(ATexto);
end;

function ParametrosOaep: JAlgorithmParameterSpec;
begin
  // o Keystore só aceita MGF1 com SHA-1; sem dizer isso explicitamente, cifrar (fora do
  // Keystore) usaria MGF1 com SHA-256 e decifrar (dentro dele) falharia
  Result := TJFVOAEPParameterSpec.JavaClass.init(StringToJString('SHA-256'), StringToJString('MGF1'),
    TJFVMGF1ParameterSpec.JavaClass.SHA1, TJFVPSource_PSpecified.JavaClass.DEFAULT);
end;

{ TCofreKeystore }

constructor TCofreKeystore.Create;
begin
  inherited Create;
  FBiometria := TBiometricAuth.Create(nil);
  FBiometria.BiometricStrengths := [TBiometricStrength.Strong];
  FBiometria.PromptTitle := 'Força de Vendas';
  FBiometria.PromptDescription := 'Confirme a sua digital para entrar';
  FBiometria.PromptCancelButtonText := 'Usar senha';
  FBiometria.OnAuthenticateSuccess := BiometriaOk;
  FBiometria.OnAuthenticateFail := BiometriaFalhou;
end;

destructor TCofreKeystore.Destroy;
begin
  FBiometria.Free;
  inherited;
end;

function TCofreKeystore.Keystore: JKeyStore;
begin
  Result := TJKeyStore.JavaClass.getInstance(StringToJString('AndroidKeyStore'));
  Result.load(nil);
end;

procedure TCofreKeystore.GarantirChave;
var
  LBuilder: JFVKeyGenParameterSpec_Builder;
  LGerador: JFVKeyPairGenerator;
begin
  if Keystore.containsAlias(StringToJString(ALIAS)) then
    Exit;
  LBuilder := TJFVKeyGenParameterSpec_Builder.JavaClass.init(StringToJString(ALIAS), PURPOSE_ENCRYPT or PURPOSE_DECRYPT)
    .setDigests(ListaJava('SHA-256'))
    .setEncryptionPaddings(ListaJava('OAEPPadding'))
    .setUserAuthenticationRequired(False);
  LGerador := TJFVKeyPairGenerator.JavaClass.getInstance(StringToJString('RSA'), StringToJString('AndroidKeyStore'));
  LGerador.initialize(LBuilder.build);
  LGerador.generateKeyPair;
end;

function TCofreKeystore.Disponivel: Boolean;
begin
  Result := FBiometria.CanAuthenticate;
end;

function TCofreKeystore.ExigeBiometria: Boolean;
begin
  Result := True;
end;

function TCofreKeystore.Guardar(const ASegredo: string): TBytes;
var
  LCifra: JFVCipher;
begin
  GarantirChave;
  LCifra := TJFVCipher.JavaClass.getInstance(StringToJString(TRANSFORMACAO));
  LCifra.init(TJCipher.JavaClass.ENCRYPT_MODE, Keystore.getCertificate(StringToJString(ALIAS)).getPublicKey,
    ParametrosOaep);
  Result := DoJava(LCifra.doFinal(ParaJava(TEncoding.UTF8.GetBytes(ASegredo))));
end;

procedure TCofreKeystore.Abrir(const ACifrado: TBytes; const ASucesso: TProc<string>; const AFalha: TProc<TFalhaCofre>);
begin
  if not Keystore.containsAlias(StringToJString(ALIAS)) then
  begin
    AFalha(TFalhaCofre.ChaveInvalidada);
    Exit;
  end;
  FFalha := AFalha;
  FSucesso :=
    procedure
    var
      LCifra: JFVCipher;
      LChave: JKey;
    begin
      try
        LChave := Keystore.getKey(StringToJString(ALIAS), nil);
        LCifra := TJFVCipher.JavaClass.getInstance(StringToJString(TRANSFORMACAO));
        LCifra.init(TJCipher.JavaClass.DECRYPT_MODE, LChave, ParametrosOaep);
        ASucesso(TEncoding.UTF8.GetString(DoJava(LCifra.doFinal(ParaJava(ACifrado)))));
      except
        on E: Exception do
          if E.Message.Contains('KeyPermanentlyInvalidated') then
            AFalha(TFalhaCofre.ChaveInvalidada)
          else
            AFalha(TFalhaCofre.Erro);
      end;
    end;
  FBiometria.Authenticate;
end;

procedure TCofreKeystore.BiometriaOk(Sender: TObject);
var
  LSucesso: TProc;
begin
  LSucesso := FSucesso;
  FSucesso := nil;
  FFalha := nil;
  if Assigned(LSucesso) then
    LSucesso();
end;

procedure TCofreKeystore.BiometriaFalhou(Sender: TObject; const AMotivo: TBiometricFailReason; const AMensagem: string);
var
  LFalha: TProc<TFalhaCofre>;
begin
  LFalha := FFalha;
  FSucesso := nil;
  FFalha := nil;
  if not Assigned(LFalha) then
    Exit;
  if AMotivo in [TBiometricFailReason.Cancelled, TBiometricFailReason.Fallback] then
    LFalha(TFalhaCofre.Cancelado)
  else
    LFalha(TFalhaCofre.Erro);
end;

procedure TCofreKeystore.Esquecer;
var
  LKeystore: JKeyStore;
begin
  LKeystore := Keystore;
  if LKeystore.containsAlias(StringToJString(ALIAS)) then
    LKeystore.deleteEntry(StringToJString(ALIAS));
  if LKeystore.containsAlias(StringToJString(ALIAS_ANTIGO)) then
    LKeystore.deleteEntry(StringToJString(ALIAS_ANTIGO));
end;

{ TBiometriaAndroid }

constructor TBiometriaAndroid.Create;
begin
  inherited Create;
  FBiometria := TBiometricAuth.Create(nil);
  FBiometria.BiometricStrengths := [TBiometricStrength.Strong];
end;

destructor TBiometriaAndroid.Destroy;
begin
  FBiometria.Free;
  inherited;
end;

function TBiometriaAndroid.Disponivel: Boolean;
begin
  Result := FBiometria.CanAuthenticate;
end;

{ TLeitorAndroid }

function TLeitorAndroid.Disponivel: Boolean;
begin
  Result := Assigned(AbrirLeitorCamera);
end;

procedure TLeitorAndroid.Ler(const ACallback: TProc<string>);
begin
  if Assigned(AbrirLeitorCamera) then
    AbrirLeitorCamera(ACallback)
  else
    ACallback('');
end;

{ TArquivosAndroid }

function UriDoArquivo(const AArquivo: string): Jnet_Uri;
begin
  Result := TAndroidHelper.JFileToJURI(TJFile.JavaClass.init(StringToJString(AArquivo)));
end;

procedure TArquivosAndroid.AbrirPdf(const AArquivo: string);
var
  LIntent: JIntent;
begin
  LIntent := TJIntent.JavaClass.init(TJIntent.JavaClass.ACTION_VIEW);
  LIntent.setDataAndType(UriDoArquivo(AArquivo), StringToJString('application/pdf'));
  LIntent.addFlags(TJIntent.JavaClass.FLAG_GRANT_READ_URI_PERMISSION);
  TAndroidHelper.Activity.startActivity(TJIntent.JavaClass.createChooser(LIntent, StrToJCharSequence('Abrir PDF')));
end;

procedure TArquivosAndroid.Compartilhar(const AArquivo: string);
var
  LIntent: JIntent;
begin
  LIntent := TJIntent.JavaClass.init(TJIntent.JavaClass.ACTION_SEND);
  LIntent.setType(StringToJString('application/pdf'));
  LIntent.putExtra(TJIntent.JavaClass.EXTRA_STREAM, TJParcelable.Wrap((UriDoArquivo(AArquivo) as ILocalObject).GetObjectID));
  LIntent.addFlags(TJIntent.JavaClass.FLAG_GRANT_READ_URI_PERMISSION);
  TAndroidHelper.Activity.startActivity(TJIntent.JavaClass.createChooser(LIntent, StrToJCharSequence('Compartilhar PDF')));
end;

procedure TArquivosAndroid.AbrirRota(ALatitude, ALongitude: Double);
var
  LCoordenadas: string;
  LIntent: JIntent;
begin
  LCoordenadas := Format('%.6f,%.6f', [ALatitude, ALongitude], TFormatSettings.Invariant);
  // navegação direta no Google Maps; sem ele, qualquer app de mapas (Waze, OsmAnd...) pelo geo:
  LIntent := TJIntent.JavaClass.init(TJIntent.JavaClass.ACTION_VIEW,
    TJnet_Uri.JavaClass.parse(StringToJString('google.navigation:q=' + LCoordenadas)));
  if LIntent.resolveActivity(TAndroidHelper.Context.getPackageManager) = nil then
    LIntent := TJIntent.JavaClass.init(TJIntent.JavaClass.ACTION_VIEW,
      TJnet_Uri.JavaClass.parse(StringToJString('geo:' + LCoordenadas + '?q=' + LCoordenadas)));
  TAndroidHelper.Activity.startActivity(LIntent);
end;

function TArquivosAndroid.TemCamera: Boolean;
begin
  Result := True;
end;

function PlataformaAndroid: TPlataforma;
begin
  Result.Localizacao := TLocalizacaoSensor.Create;
  Result.LeitorCodigo := TLeitorAndroid.Create;
  Result.Biometria := TBiometriaAndroid.Create;
  Result.Cofre := TCofreKeystore.Create;
  Result.Arquivos := TArquivosAndroid.Create;
end;
{$ENDIF}

end.
