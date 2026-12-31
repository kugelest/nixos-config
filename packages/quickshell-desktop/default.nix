{
  lib,
  stdenvNoCC,
  makeWrapper,
  jq,
  qt6,
  quickshell,
  coreutils,
  curl,
  findutils,
  gawk,
  gnugrep,
  gnused,
  procps,
  xdg-utils,
}: let
  runtimeDeps = [
    coreutils
    curl
    findutils
    gawk
    gnugrep
    gnused
    procps
    xdg-utils
  ];
in
  stdenvNoCC.mkDerivation {
    pname = "quickshell-desktop";
    version = "0.1.0";

    src = ./src;

    nativeBuildInputs = [makeWrapper];
    nativeCheckInputs = [jq qt6.qtdeclarative];
    dontWrapQtApps = true;
    doCheck = true;

    checkPhase = ''
      runHook preCheck

      for f in qml/shell.qml qml/Launcher.qml qml/Theme.qml qml/Bar.qml qml/Notifications.qml; do
        test -s "$f" || { echo "Missing required QML file: $f"; exit 1; }
      done

      for qml in qml/*.qml; do
        qmlformat "$qml" > /dev/null
      done

      for script in scripts/*.sh; do
        sh -n "$script"
      done

      jq -e '
        type == "array" and length > 0 and all(
          type == "object"
          and (.id | type == "string" and length > 0)
          and (.name | type == "string" and length > 0)
          and (.kittyColors | type == "array" and length == 16)
        )
      ' data/themes.json > /dev/null

      for f in data/*.json; do
        [ "$f" = "data/themes.json" ] && continue
        jq -e '
          type == "object"
          and (.id | type == "string" and length > 0)
          and (.label | type == "string" and length > 0)
          and (.items | type == "array" and all(
            type == "object"
            and (.id | type == "string" and length > 0)
            and (.name | type == "string" and length > 0)
            and (.icon | type == "string" and length > 0)
            and (.command | type == "array" and length > 0 and all(type == "string"))
          ))
        ' "$f" > /dev/null
      done

      runHook postCheck
    '';

    installPhase = ''
      runHook preInstall

      mkdir -p "$out/share/quickshell" "$out/bin"
      cp -r . "$out/share/quickshell/"

      for script in "$out/share/quickshell/scripts/"*.sh; do
        chmod +x "$script"
      done

      makeWrapper "$out/share/quickshell/scripts/open-bookmark.sh" "$out/bin/qs-open-bookmark" \
        --prefix PATH : "${lib.makeBinPath runtimeDeps}"

      makeWrapper "${quickshell}/bin/quickshell" "$out/bin/quickshell" \
        --set-default QS_CONFIG_PATH "$out/share/quickshell/qml" \
        --set-default QS_DESKTOP_ROOT "$out/share/quickshell" \
        --prefix PATH : "${lib.makeBinPath runtimeDeps}" \
        --suffix PATH : "$out/bin"

      makeWrapper "${quickshell}/bin/qs" "$out/bin/qs" \
        --set-default QS_CONFIG_PATH "$out/share/quickshell/qml" \
        --set-default QS_DESKTOP_ROOT "$out/share/quickshell" \
        --prefix PATH : "${lib.makeBinPath runtimeDeps}" \
        --suffix PATH : "$out/bin"

      runHook postInstall
    '';

    meta = {
      description = "Wrapped Quickshell desktop shell configuration";
      mainProgram = "quickshell";
      platforms = lib.platforms.linux;
    };
  }
