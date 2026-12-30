{
  lib,
  stdenv,
  cmake,
  ninja,
  pkg-config,
  unzip,
  fetchurl,
  makeDesktopItem,
  copyDesktopItems,
  onnxruntime,
  # Linux audio & GUI dependencies for JUCE
  alsa-lib,
  libjack2,
  freetype,
  fontconfig,
  gtk3,
  libX11,
  libXext,
  libXinerama,
  libXrandr,
  libXcursor,
  libXcomposite,
  libGL,
  curl,
  # Optional GPU backends (Linux)
  rocmSupport ? false,
  cudaSupport ? false,
  # Build options
  enableTests ? false,
}:
assert !(rocmSupport && cudaSupport);
let
  ort =
    if rocmSupport then
      onnxruntime.override {
        rocmSupport = true;
      }
    else if cudaSupport then
      onnxruntime.override {
        cudaSupport = true;
      }
    else
      onnxruntime;

  gameModels = fetchurl {
    url = "https://github.com/openvpi/GAME/releases/download/v1.0.3/GAME-1.0.3-small-onnx.zip";
    hash = "sha256-ALoMZBFba4dNnqSv0+bPgiq9oqBOUlaSM7CgRP1A5Og=";
  };

  basicPitchModel = fetchurl {
    url = "https://github.com/SessionLoops/PitchNet/releases/download/models/basic_pitch_nmp.onnx";
    hash = "sha256-LDwdFEv6Ya0jbpLhacE1NciARpoSoEfU5zRR8sBZoOw=";
  };

  yamnetModel = fetchurl {
    url = "https://github.com/SessionLoops/PitchNet/releases/download/models/yamnet.onnx";
    hash = "sha256-Ey1s8qkr1uKy9S7yKKUr7eQhlNGqljnN8L2jTpAFah8=";
  };

  coremlVocoder = fetchurl {
    url = "https://github.com/SessionLoops/PitchNet/releases/download/models/pc_nsf_hifigan.mlmodelc.zip";
    hash = "sha256-5RHsp3P9T8SE2h7lpf8r90UVZYcZTg3OuQ9LXGIn40E=";
  };

  ortLibExt = stdenv.hostPlatform.extensions.sharedLibrary;

  desktopItem = makeDesktopItem {
    name = "pitchnet";
    desktopName = "PitchNet";
    genericName = "Pitch & Timing Editor";
    comment = "Open-source vocal and polyphonic pitch editor with neural resynthesis";
    exec = "pitchnet %F";
    icon = "pitchnet";
    categories = [
      "AudioVideo"
      "Audio"
      "AudioVideoEditing"
    ];
    mimeTypes = [
      "audio/wav"
      "audio/x-wav"
      "audio/flac"
      "audio/mpeg"
      "audio/ogg"
      "audio/aiff"
    ];
  };
in
stdenv.mkDerivation {
  pname =
    "pitchnet" + lib.optionalString rocmSupport "-rocm" + lib.optionalString cudaSupport "-cuda";
  version = "1.1.0";

  src = lib.cleanSourceWith {
    src = ../.;
    filter =
      path: type:
      let
        base = baseNameOf path;
      in
      !(base == ".git" || base == "build" || base == "result");
  };

  nativeBuildInputs = [
    cmake
    ninja
    pkg-config
    unzip
  ]
  ++ lib.optionals stdenv.hostPlatform.isLinux [
    copyDesktopItems
  ];

  buildInputs = [
    ort
  ]
  ++ lib.optionals stdenv.hostPlatform.isLinux [
    alsa-lib
    libjack2
    freetype
    fontconfig
    gtk3
    libX11
    libXext
    libXinerama
    libXrandr
    libXcursor
    libXcomposite
    libGL
    curl
  ];

  desktopItems = lib.optionals stdenv.hostPlatform.isLinux [ desktopItem ];

  preConfigure = ''
    mkdir -p Resources/models/GAME
    unzip -q -o ${gameModels} -d "$TMPDIR/game_models"
    find "$TMPDIR/game_models" -type f \( -name '*.onnx' -o -name 'config.json' \) \
      -exec cp {} Resources/models/GAME/ \;

    cp ${basicPitchModel} Resources/models/basic_pitch_nmp.onnx
    cp ${yamnetModel} Resources/models/yamnet.onnx
  ''
  + lib.optionalString stdenv.hostPlatform.isDarwin ''
    unzip -q -o ${coremlVocoder} -d Resources/models
  '';

  cmakeFlags = [
    (lib.cmakeBool "PITCHNET_USE_SYSTEM_ONNXRUNTIME" true)
    (lib.cmakeFeature "ONNXRUNTIME_INCLUDE_DIR" "${ort.dev}/include/onnxruntime")
    (lib.cmakeFeature "ONNXRUNTIME_LIBRARY" "${ort}/lib/libonnxruntime${ortLibExt}")
    (lib.cmakeFeature "PITCHNET_SYSTEM_RESOURCES_DIR" "${placeholder "out"}/share/pitchnet")
    (lib.cmakeBool "USE_MIGRAPHX" rocmSupport)
    (lib.cmakeBool "USE_CUDA" cudaSupport)
    (lib.cmakeBool "PITCHNET_BUILD_TESTS" enableTests)
  ]
  ++ lib.optionals stdenv.cc.isGNU [
    # JUCE enables -flto in Release builds; static archives need gcc-ar/gcc-ranlib
    # so the linker plugin indexes LTO symbols in pitchnet_core and pitchnet_ui.
    (lib.cmakeFeature "CMAKE_AR" "${stdenv.cc.cc}/bin/gcc-ar")
    (lib.cmakeFeature "CMAKE_RANLIB" "${stdenv.cc.cc}/bin/gcc-ranlib")
  ]
  ++ lib.optionals stdenv.hostPlatform.isDarwin [
    (lib.cmakeFeature "CMAKE_OSX_ARCHITECTURES" (
      if stdenv.hostPlatform.isAarch64 then "arm64" else "x86_64"
    ))
  ];

  env = lib.optionalAttrs stdenv.cc.isGNU {
    NIX_CFLAGS_LINK = "-flto=auto";
  };

  # JUCE's build produces both PitchNet (Standalone) and PitchNetPlugin_VST3 (and AU on macOS).
  cmakeBuildType = "Release";

  doCheck = enableTests;

  installPhase =
    if stdenv.hostPlatform.isLinux then
      ''
        runHook preInstall

        mkdir -p $out/bin $out/lib/vst3 $out/share/pitchnet $out/share/icons/hicolor/512x512/apps

        install -Dm755 PitchNet_artefacts/Release/PitchNet $out/bin/pitchnet
        cp -r PitchNetPlugin_artefacts/Release/VST3/PitchNet.vst3 $out/lib/vst3/

        cp -r ../Resources/models $out/share/pitchnet/
        cp -r ../Resources/lang $out/share/pitchnet/
        cp -r ../Resources/fonts $out/share/pitchnet/
        cp -r ../Resources/images $out/share/pitchnet/
        install -Dm644 ../Resources/images/icon.png $out/share/icons/hicolor/512x512/apps/pitchnet.png

        runHook postInstall
      ''
    else
      ''
        runHook preInstall

        mkdir -p $out/Applications \
          "$out/Library/Audio/Plug-Ins/VST3" \
          "$out/Library/Audio/Plug-Ins/Components" \
          $out/share/pitchnet

        cp -r PitchNet_artefacts/Release/PitchNet.app $out/Applications/
        cp -r PitchNetPlugin_artefacts/Release/VST3/PitchNet.vst3 "$out/Library/Audio/Plug-Ins/VST3/"
        if [ -d PitchNetPlugin_artefacts/Release/AU/PitchNet.component ]; then
          cp -r PitchNetPlugin_artefacts/Release/AU/PitchNet.component "$out/Library/Audio/Plug-Ins/Components/"
        fi

        cp -r ../Resources/models $out/share/pitchnet/
        cp -r ../Resources/lang $out/share/pitchnet/
        cp -r ../Resources/fonts $out/share/pitchnet/
        cp -r ../Resources/images $out/share/pitchnet/

        runHook postInstall
      '';

  meta = with lib; {
    description = "Open-source vocal and polyphonic pitch editor with neural resynthesis";
    homepage = "https://github.com/SessionLoops/PitchNet";
    license = licenses.agpl3Only;
    platforms = platforms.linux ++ platforms.darwin;
    mainProgram = "pitchnet";
  };
}
