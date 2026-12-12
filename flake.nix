{
  description = "Yocto & Embedded Linux course - development shell";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};

      # Prebuilt Bootlin cross toolchain (aarch64, glibc), pinned by hash.
      # The hash matches Bootlin's published .sha256 file.
      bootlinAarch64 = pkgs.stdenvNoCC.mkDerivation rec {
        pname = "bootlin-aarch64-glibc";
        version = "stable-2026.08-1";

        src = pkgs.fetchurl {
          url = "https://toolchains.bootlin.com/downloads/releases/toolchains/aarch64/tarballs/aarch64--glibc--${version}.tar.xz";
          hash = "sha256-AhPvrJtVd/INWN6UMZYKGRNH/8Ileyf/5yUFIr8feGc=";
        };

        dontConfigure = true;
        dontBuild = true;
        # Keep the prebuilt binaries untouched (no stripping or patching).
        dontFixup = true;

        installPhase = ''
          runHook preInstall
          cp -r . $out
          # Rewrite the build machine's paths to the store path.
          sh $out/relocate-sdk.sh 2>/dev/null
          runHook postInstall
        '';
      };
    in
    {
      packages.${system}.bootlin-aarch64 = bootlinAarch64;

      devShells.${system}.default = pkgs.mkShell {
        packages = with pkgs; [
          bootlinAarch64
          gnumake
          file        # check the architecture of the built binaries
          qemu-user   # run aarch64 binaries on the host: qemu-aarch64 -L $SYSROOT ./prog
        ];

        shellHook = ''
          export CROSS_COMPILE=aarch64-linux-
          export SYSROOT=${bootlinAarch64}/aarch64-buildroot-linux-gnu/sysroot
        '';
      };
    };
}
