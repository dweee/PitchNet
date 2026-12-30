self:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.pitchnet;
  system = pkgs.stdenv.hostPlatform.system;
  isDarwin = pkgs.stdenv.hostPlatform.isDarwin;
  defaultPkg =
    if cfg.rocmSupport then
      self.packages.${system}.pitchnet-rocm
    else if cfg.cudaSupport then
      self.packages.${system}.pitchnet-cuda
    else
      self.packages.${system}.pitchnet;
in
{
  options.programs.pitchnet = {
    enable = lib.mkEnableOption "PitchNet pitch and timing editor (Standalone + VST3/AU)";

    rocmSupport = lib.mkEnableOption "AMD ROCm / MIGraphX GPU acceleration for PitchNet (Linux)";

    cudaSupport = lib.mkEnableOption "NVIDIA CUDA GPU acceleration for PitchNet (Linux)";

    package = lib.mkOption {
      type = lib.types.package;
      default = defaultPkg;
      defaultText = lib.literalExpression "inputs.pitchnet.packages.\${system}.pitchnet";
      description = "PitchNet package to install.";
    };

    linkPlugins = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Symlink VST3 (and AU on macOS) plugins into the user plugin directory.";
    };

    gpuOnBattery = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Allow MIGraphX GPU inference by default while running on battery power.";
    };

    migraphxFp16 = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Enable experimental FP16 precision for the MIGraphX vocoder backend.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = !(cfg.rocmSupport && cfg.cudaSupport);
        message = "programs.pitchnet.rocmSupport and programs.pitchnet.cudaSupport are mutually exclusive.";
      }
    ];

    home.packages = [ cfg.package ];

    home.file = lib.mkIf cfg.linkPlugins (
      if isDarwin then
        {
          "Library/Audio/Plug-Ins/VST3/PitchNet.vst3".source =
            "${cfg.package}/Library/Audio/Plug-Ins/VST3/PitchNet.vst3";
          "Library/Audio/Plug-Ins/Components/PitchNet.component".source =
            "${cfg.package}/Library/Audio/Plug-Ins/Components/PitchNet.component";
        }
      else
        {
          ".vst3/PitchNet.vst3".source = "${cfg.package}/lib/vst3/PitchNet.vst3";
        }
    );

    home.sessionVariables =
      lib.optionalAttrs cfg.gpuOnBattery {
        PITCHNET_GPU_ON_BATTERY = "1";
      }
      // lib.optionalAttrs cfg.migraphxFp16 {
        PITCHNET_MIGRAPHX_FP16 = "1";
      };
  };
}
