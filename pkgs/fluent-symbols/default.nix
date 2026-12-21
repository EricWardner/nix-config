{
  lib,
  stdenvNoCC,
  fetchurl,
  python3,
}:
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "fluent-symbols";
  version = "1.1.348";

  src = fetchurl {
    url = "https://registry.npmjs.org/@fluentui/svg-icons/-/svg-icons-${finalAttrs.version}.tgz";
    hash = "sha256-SA8AuIoB6QEJG+X+Pfoq7s5G060x2mhBQyen5hYbAYM=";
  };
  sourceRoot = "package";

  nativeBuildInputs = [ (python3.withPackages (p: [ p.fonttools ])) ];

  buildPhase = ''
    runHook preBuild
    cp ${./icons}/*.svg icons/
    python3 ${./build.py} ${./glyphs.json} icons FluentSymbols.otf
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm444 FluentSymbols.otf -t $out/share/fonts/opentype
    runHook postInstall
  '';

  meta = {
    description = "The islands shell's icons, from Microsoft's Fluent UI System Icons, as a font";
    homepage = "https://github.com/microsoft/fluentui-system-icons";
    license = lib.licenses.mit;
  };
})
