unit Infra.Android.Keystore;

{
  Importações JNI que o Delphi não traz prontas (ou traz com o método que precisamos
  comentado), só o necessário para o cofre do refresh token no Android Keystore.
}

interface

{$IFDEF ANDROID}
uses
  Androidapi.JNIBridge, Androidapi.JNI.JavaTypes, Androidapi.JNI.Java.Security;

type
  JFVCipher = interface;
  JFVKeyPairGenerator = interface;
  JFVKeyGenParameterSpec = interface;
  JFVKeyGenParameterSpec_Builder = interface;
  JFVOAEPParameterSpec = interface;
  JFVMGF1ParameterSpec = interface;
  JFVPSource = interface;
  JFVPSource_PSpecified = interface;

  JFVCipherClass = interface(JObjectClass)
    ['{0E6A3B2C-4D5F-4A7B-9C1D-3E5F7A9B1C01}']
    {class} function getInstance(transformation: JString): JFVCipher; cdecl;
  end;
  [JavaSignature('javax/crypto/Cipher')]
  JFVCipher = interface(JObject)
    ['{1F7B4C3D-5E6A-4B8C-0D2E-4F6A8B0C2D02}']
    procedure init(opmode: Integer; key: JKey; params: JAlgorithmParameterSpec); cdecl; overload;
    function doFinal(input: TJavaArray<Byte>): TJavaArray<Byte>; cdecl;
  end;
  TJFVCipher = class(TJavaGenericImport<JFVCipherClass, JFVCipher>) end;

  JFVKeyPairGeneratorClass = interface(JObjectClass)
    ['{2A8C5D4E-6F7B-4C9D-1E3F-5A7B9C1D3E03}']
    {class} function getInstance(algorithm: JString; provider: JString): JFVKeyPairGenerator; cdecl;
  end;
  [JavaSignature('java/security/KeyPairGenerator')]
  JFVKeyPairGenerator = interface(JObject)
    ['{3B9D6E5F-7A8C-4D0E-2F4A-6B8C0D2E4F04}']
    procedure initialize(params: JAlgorithmParameterSpec); cdecl; overload;
    function generateKeyPair: JKeyPair; cdecl;
  end;
  TJFVKeyPairGenerator = class(TJavaGenericImport<JFVKeyPairGeneratorClass, JFVKeyPairGenerator>) end;

  JFVKeyGenParameterSpecClass = interface(JAlgorithmParameterSpecClass)
    ['{4C0E7F6A-8B9D-4E1F-3A5B-7C9D1E3F5A05}']
  end;
  [JavaSignature('android/security/keystore/KeyGenParameterSpec')]
  JFVKeyGenParameterSpec = interface(JAlgorithmParameterSpec)
    ['{5D1F8A7B-9C0E-4F2A-4B6C-8D0E2F4A6B06}']
  end;
  TJFVKeyGenParameterSpec = class(TJavaGenericImport<JFVKeyGenParameterSpecClass, JFVKeyGenParameterSpec>) end;

  JFVKeyGenParameterSpec_BuilderClass = interface(JObjectClass)
    ['{6E2A9B8C-0D1F-4A3B-5C7D-9E1F3A5B7C07}']
    {class} function init(keystoreAlias: JString; purposes: Integer): JFVKeyGenParameterSpec_Builder; cdecl;
  end;
  [JavaSignature('android/security/keystore/KeyGenParameterSpec$Builder')]
  JFVKeyGenParameterSpec_Builder = interface(JObject)
    ['{7F3B0C9D-1E2A-4B4C-6D8E-0F2A4B6C8D08}']
    function setDigests(digests: TJavaObjectArray<JString>): JFVKeyGenParameterSpec_Builder; cdecl;
    function setEncryptionPaddings(paddings: TJavaObjectArray<JString>): JFVKeyGenParameterSpec_Builder; cdecl;
    function setUserAuthenticationRequired(required: Boolean): JFVKeyGenParameterSpec_Builder; cdecl;
    function setUserAuthenticationValidityDurationSeconds(seconds: Integer): JFVKeyGenParameterSpec_Builder; cdecl;
    function setUserAuthenticationParameters(timeout: Integer; type_: Integer): JFVKeyGenParameterSpec_Builder; cdecl;
    function setInvalidatedByBiometricEnrollment(invalidate: Boolean): JFVKeyGenParameterSpec_Builder; cdecl;
    function build: JFVKeyGenParameterSpec; cdecl;
  end;
  TJFVKeyGenParameterSpec_Builder = class(TJavaGenericImport<JFVKeyGenParameterSpec_BuilderClass,
    JFVKeyGenParameterSpec_Builder>) end;

  JFVPSourceClass = interface(JObjectClass)
    ['{8A4C1D0E-2F3B-4C5D-7E9F-1A3B5C7D9E09}']
  end;
  [JavaSignature('javax/crypto/spec/PSource')]
  JFVPSource = interface(JObject)
    ['{9B5D2E1F-3A4C-4D6E-8F0A-2B4C6D8E0F10}']
  end;
  TJFVPSource = class(TJavaGenericImport<JFVPSourceClass, JFVPSource>) end;

  JFVPSource_PSpecifiedClass = interface(JFVPSourceClass)
    ['{0C6E3F2A-4B5D-4E7F-9A1B-3C5D7E9F1A11}']
    {class} function _GetDEFAULT: JFVPSource_PSpecified; cdecl;
    {class} property DEFAULT: JFVPSource_PSpecified read _GetDEFAULT;
  end;
  [JavaSignature('javax/crypto/spec/PSource$PSpecified')]
  JFVPSource_PSpecified = interface(JFVPSource)
    ['{1D7F4A3B-5C6E-4F8A-0B2C-4D6E8F0A2B12}']
  end;
  TJFVPSource_PSpecified = class(TJavaGenericImport<JFVPSource_PSpecifiedClass, JFVPSource_PSpecified>) end;

  JFVMGF1ParameterSpecClass = interface(JAlgorithmParameterSpecClass)
    ['{2E8A5B4C-6D7F-4A9B-1C3D-5E7F9A1B3C13}']
    {class} function _GetSHA1: JFVMGF1ParameterSpec; cdecl;
    {class} property SHA1: JFVMGF1ParameterSpec read _GetSHA1;
  end;
  [JavaSignature('java/security/spec/MGF1ParameterSpec')]
  JFVMGF1ParameterSpec = interface(JAlgorithmParameterSpec)
    ['{3F9B6C5D-7E8A-4B0C-2D4E-6F8A0B2C4D14}']
  end;
  TJFVMGF1ParameterSpec = class(TJavaGenericImport<JFVMGF1ParameterSpecClass, JFVMGF1ParameterSpec>) end;

  JFVOAEPParameterSpecClass = interface(JAlgorithmParameterSpecClass)
    ['{4A0C7D6E-8F9B-4C1D-3E5F-7A9B1C3D5E15}']
    {class} function init(mdName: JString; mgfName: JString; mgfSpec: JAlgorithmParameterSpec;
      pSrc: JFVPSource): JFVOAEPParameterSpec; cdecl;
  end;
  [JavaSignature('javax/crypto/spec/OAEPParameterSpec')]
  JFVOAEPParameterSpec = interface(JAlgorithmParameterSpec)
    ['{5B1D8E7F-9A0C-4D2E-4F6A-8B0C2D4E6F16}']
  end;
  TJFVOAEPParameterSpec = class(TJavaGenericImport<JFVOAEPParameterSpecClass, JFVOAEPParameterSpec>) end;

const
  // android.security.keystore.KeyProperties
  PURPOSE_ENCRYPT = 1;
  PURPOSE_DECRYPT = 2;
  AUTH_BIOMETRIC_STRONG = 1;
{$ENDIF}

implementation

end.
