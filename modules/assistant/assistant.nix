{ inputs, ... }:
{
  flake.modules.homeManager.assistant =
    {
      lib,
      pkgs,
      utils,
      ...
    }:
    let
      quickshell = inputs.quickshell.packages.${pkgs.stdenv.hostPlatform.system}.default;

      sopro = pkgs.python3Packages.buildPythonPackage {
        pname = "sopro";
        version = "2.2.0";
        format = "wheel";
        src = pkgs.python3Packages.fetchPypi {
          pname = "sopro";
          version = "2.2.0";
          format = "wheel";
          python = "py3";
          dist = "py3";
          hash = "sha256-Wy6w+MMDa1vGr3yKyY0PMgM1Ns7oArhuIMONmzhWrBM=";
        };
        dependencies = with pkgs.python3Packages; [
          # keep-sorted start
          huggingface-hub
          numpy
          safetensors
          sentencepiece
          soundfile
          torch
          torchaudio
          # keep-sorted end
        ];
      };
      voice = pkgs.linkFarm "assistant-voice" (
        lib.mapAttrs
          (
            file: sha256:
            pkgs.fetchurl {
              name = "assistant-voice-${file}";
              url = "https://huggingface.co/samuel-vitorino/sopro-v2-turbo/resolve/c12d0dc7c4a33b3cb6ea3d11ceb70bc60c7c6312/${file}";
              inherit sha256;
            }
          )
          {
            "config.json" = "9d5a45b510a0e24620700e0f80288cff2441b9d826416d6fd7ef745b485476f4";
            "model.safetensors" = "4a68c1b636b1201cb5f808475a8c05d9711dae041f2933084c9cf4f6f12677e3";
            "semantic_encoder.safetensors" = "d1d1bccdfffdcd6d01d802a3e5dbefa0674c660f5022d87ec14e3271596c5c5f";
            "speaker_encoder.safetensors" = "67422a45d801542ee0aa55ce824f570ceb1c6b2283b4e74978c1b4673b49acd7";
            "tokenizer.model" = "2d76e7a4e8dbd0a4d2137c13200ac9710ad3fd93fad20a61f71102ab7bae754d";
            "vocoder.safetensors" = "07e5561491cce41f7f90cfdb94b2ff263ff5742c3d89339db99b17ad82cc3f44";
          }
      );
      timbre = pkgs.fetchurl {
        name = "assistant-timbre.wav";
        url = "https://huggingface.co/joserui/tiny-voca-pt-pt/resolve/faba20309ed835125782d9fd72f70de0c0da9a63/samples/M02-4-longa.wav";
        sha256 = "6539386d2a74895f573a51bfe5ce0dcb5eefabc54cc6e5f1bae792fd142f2745";
      };
      vad = pkgs.fetchurl {
        name = "assistant-vad.onnx";
        url = "https://github.com/snakers4/silero-vad/raw/v6.2/src/silero_vad/data/silero_vad.onnx";
        sha256 = "1a153a22f4509e292a94e67d6f9b85e8deb25b4988682b7e174c65279d8788e3";
      };
      speech = pkgs.fetchurl {
        name = "assistant-speech.bin";
        url = "https://huggingface.co/ggerganov/whisper.cpp/resolve/5359861c739e955e79d9a303bcbc70fb988958b1/ggml-large-v3-turbo-q5_0.bin";
        sha256 = "394221709cd5ad1f40c46e6031ca61bce88931e6e088c188294c6d5a55ffa7e2";
      };

      engine = pkgs.writeShellApplication {
        name = "assistant-engine";
        runtimeInputs = [
          # keep-sorted start
          (pkgs.python3.withPackages (ps: [
            ps.evdev
            ps.num2words
            ps.numpy
            ps.onnxruntime
            sopro
          ]))
          pkgs.ffmpeg-headless
          pkgs.gpu-screen-recorder
          pkgs.grim
          pkgs.hyprland
          pkgs.pipewire
          pkgs.poppler-utils
          pkgs.whisper-cpp-vulkan
          pkgs.wtype
          # keep-sorted end
        ];
        runtimeEnv.ASSISTANT_MODELS = pkgs.writers.writeJSON "assistant-models.json" {
          timbre = "${timbre}";
          voz = "${voice}";
          vad = "${vad}";
          fala = "${speech}";
          gpu = "1";
        };
        text = ''exec python3 ${../../scripts/assistant}/engine.py "$@"'';
      };
      launch =
        name: script:
        pkgs.writeShellApplication {
          inherit name;
          runtimeInputs = [
            # keep-sorted start
            engine
            quickshell
            # keep-sorted end
          ];
          runtimeEnv.__EGL_VENDOR_LIBRARY_FILENAMES = "/run/opengl-driver/share/glvnd/egl_vendor.d/50_mesa.json";
          text = builtins.readFile script;
        };
      assistant = launch "assistant" ../../scripts/assistant/assistant.sh;
      links = name: file: {
        "quickshell/${name}/shell.qml".source =
          utils.create_symlink "${utils.dotfiles}/assistant/qml/${file}";
        "quickshell/${name}/assistant".source =
          utils.create_symlink "${utils.dotfiles}/assistant/qml/assistant";
        "quickshell/${name}/store".source = utils.create_symlink "${utils.dotfiles}/calendar/qml/store";
        "quickshell/${name}/ui".source = utils.create_symlink "${utils.dotfiles}/calendar/qml/ui";
        "quickshell/${name}/keys/Frame.qml".source =
          utils.create_symlink "${utils.dotfiles}/quickshell/bare/Frame.qml";
        "quickshell/${name}/keys/Inset.qml".source =
          utils.create_symlink "${utils.dotfiles}/quickshell/bare/Inset.qml";
        "quickshell/${name}/components".source =
          utils.create_symlink "${utils.dotfiles}/quickshell/components";
        "quickshell/${name}/menus".source = utils.create_symlink "${utils.dotfiles}/quickshell/menus";
        "quickshell/${name}/singletons".source =
          utils.create_symlink "${utils.dotfiles}/quickshell/singletons";
      };
    in
    {
      xdg.configFile = {
        "hypr/extra.lua".text = ''
          table.insert(blur, "assistant-card")
          bind(MOD, "U", hl.dsp.exec_cmd("${assistant}/bin/assistant"), { group = "SHELL", desc = "Voice assistant over the screen" })
        '';
      }
      // links "assistant" "shell.qml";

      driftwm.binds = [
        {
          key = "mod+u";
          action = "spawn ${assistant}/bin/assistant";
          desc = "Voice assistant over the screen";
        }
      ];

      home.packages = [
        assistant
      ];
    };
}
