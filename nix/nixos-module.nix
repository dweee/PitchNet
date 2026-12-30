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
    enable = lib.mkEnableOption "PitchNet pitch and timing editor (Standalone + VST3)";

    rocmSupport = lib.mkEnableOption "AMD ROCm / MIGraphX GPU acceleration for PitchNet";

    cudaSupport = lib.mkEnableOption "NVIDIA CUDA GPU acceleration for PitchNet";

    package = lib.mkOption {
      type = lib.types.package;
      default = defaultPkg;
      defaultText = lib.literalExpression "inputs.pitchnet.packages.\${system}.pitchnet";
      description = "PitchNet package to install.";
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

    environment.systemPackages = [ cfg.package ];

    environment.variables =
      lib.optionalAttrs cfg.gpuOnBattery {
        PITCHNET_GPU_ON_BATTERY = "1";
      }
      // lib.optionalAttrs cfg.migraphxFp16 {
        PITCHNET_MIGRAPHX_FP16 = "1";
      };
  };
}
