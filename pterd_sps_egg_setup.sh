#!/usr/bin/env bash
set -euo pipefail

# pterd_sps_egg_setup.sh — erzeugt eine importierbare Egg-Datei für Pterodactyl
WORKDIR="$(pwd)/pterd-sps-egg"
mkdir -p "$WORKDIR"

echo "[*] Schreibe Egg JSON -> $WORKDIR/egg-sps.json"
cat > "$WORKDIR/egg-sps.json" <<'JSON'
{
  "_comment": "Minecraft - ServerPackCreator Universal Import",
  "meta": {
    "version": "PTDL_v2",
    "update_url": null
  },
  "exported_at": "2025-10-28T00:00:00+00:00",
  "name": "Minecraft (ServerPackCreator – Universal)",
  "author": "generated-by-chatgpt",
  "description": "Installiert einen Minecraft-Server aus einer ServerPackCreator-Ausgabe (ZIP/TAR.GZ/JAR). Lädt optional per URL, entpackt, setzt EULA und startet entweder start.sh oder automatisch das erkannte JAR.",
  "features": null,
  "docker_images": {
    "Java 21 (Temurin)": "ghcr.io/pterodactyl/yolks:java_21",
    "Java 17 (Temurin)": "ghcr.io/pterodactyl/yolks:java_17",
    "Java 8 (Temurin)": "ghcr.io/pterodactyl/yolks:java_8"
  },
  "file_denylist": [],
  "startup": "bash /mnt/server/entry.sh",
  "config": {
    "files": "{}",
    "startup": "{\n  \"done\": \"Done (\",\n  \"userInteraction\": []\n}",
    "logs": "{}",
    "stop": "stop"
  },
  "scripts": {
    "installation": {
      "script": "#!/usr/bin/env bash\nset -euo pipefail\ncd /mnt/server\n\necho \"[SPS-EGG] Start Installation\"\n\n# 1) Optional: Archiv von URL laden\nif [[ -n \"${SERVER_ARCHIVE_URL:-}\" ]]; then\n  echo \"[SPS-EGG] Lade Archiv von URL ...\"\n  FNAME=\"serverpack_download\"\n  # robuste Downloads (auch hinter Redirects)\n  curl -fL --retry 5 --retry-delay 3 -o \"$FNAME\" \"$SERVER_ARCHIVE_URL\" || {\n    echo \"[SPS-EGG] Download fehlgeschlagen. Prüfe die URL (keine Cloudflare-Seite, direkter Datei-Link!).\";\n    exit 10;\n  }\n  # 2) Entpacken je nach Format\n  if file \"$FNAME\" | grep -qi zip; then\n    echo \"[SPS-EGG] Entpacke ZIP ...\";\n    unzip -o \"$FNAME\" >/dev/null\n  elif file \"$FNAME\" | grep -Eqi 'gzip compressed|tar archive|x-tar'; then\n    echo \"[SPS-EGG] Entpacke TAR.GZ/TAR ...\";\n    mkdir -p extracted && tar -xzf \"$FNAME\" -C extracted || tar -xf \"$FNAME\" -C extracted\n    shopt -s dotglob\n    mv -f extracted/* . || true\n    rm -rf extracted\n  else\n    echo \"[SPS-EGG] Kein Archiv erkannt – behandle Datei als JAR und nenne sie server.jar\";\n    mv -f \"$FNAME\" server.jar\n  fi\n  rm -f \"$FNAME\" || true\nelse\n  echo \"[SPS-EGG] Keine SERVER_ARCHIVE_URL gesetzt – erwarte Dateien per SFTP/Upload im /mnt/server Verzeichnis.\"\nfi\n\n# 3) EULA\nif [[ \"${EULA:-false}\" =~ ^([Tt]rue|1|yes|YES|true)$ ]]; then\n  echo \"[SPS-EGG] EULA akzeptiert\";\n  echo \"eula=true\" > eula.txt\nfi\n\n# 4) Startskripte ausführbar machen\nchmod +x start.sh run.sh *.sh 2>/dev/null || true\n\n# 5) entry.sh erzeugen (entscheidet zur Laufzeit, wie gestartet wird)\ncat > /mnt/server/entry.sh << 'EOF'\n#!/usr/bin/env bash\nset -euo pipefail\ncd /mnt/server\n\nmemM=\"${SERVER_MEMORY:-1024}\"\nJAVA_FLAGS_DEFAULT=\"-XX:+UseG1GC -XX:+ParallelRefProcEnabled -XX:MaxGCPauseMillis=200 -XX:+UnlockExperimentalVMOptions -XX:+DisableExplicitGC -XX:+AlwaysPreTouch -Dusing.aikars.flags=https://mcflags.emc.gs -Daikars.new.flags=true\"\nJAVA_FLAGS=\"${JAVA_FLAGS:-$JAVA_FLAGS_DEFAULT}\"\nNOGUI_FLAG=\"${USE_NOGUI:-true}\"\n\n# Falls EULA noch fehlt und gesetzt werden soll\nif [[ \"${EULA:-false}\" =~ ^([Tt]rue|1|yes|YES|true)$ ]] && [[ ! -f eula.txt ]]; then\n  echo \"eula=true\" > eula.txt\nfi\n\n# Priorität: eigenes start.sh / run.sh\nif [[ -x ./start.sh ]]; then\n  echo \"[ENTRY] Starte ./start.sh\"\n  exec bash ./start.sh\nfi\nif [[ -x ./run.sh ]]; then\n  echo \"[ENTRY] Starte ./run.sh\"\n  exec bash ./run.sh\nfi\n\n# Alternativ: explizites SERVER_JARFILE\nif [[ -n \"${SERVER_JARFILE:-}\" ]] && [[ -f \"${SERVER_JARFILE}\" ]]; then\n  echo \"[ENTRY] Starte ${SERVER_JARFILE}\"\n  if [[ \"$NOGUI_FLAG\" =~ ^([Tt]rue|1|yes|YES|true)$ ]]; then\n    exec java $JAVA_FLAGS -Xms${memM}M -Xmx${memM}M -jar \"$SERVER_JARFILE\" nogui\n  else\n    exec java $JAVA_FLAGS -Xms${memM}M -Xmx${memM}M -jar \"$SERVER_JARFILE\"\n  fi\nfi\n\n# Auto-Erkennung des wahrscheinlich richtigen JARs\ncand=$(ls -1t *.jar 2>/dev/null | grep -viE 'installer|bootstrap|shim|lib|library' | head -n1 || true)\nif [[ -n \"$cand\" ]]; then\n  echo \"[ENTRY] Starte erkanntes JAR: $cand\"\n  if [[ \"$NOGUI_FLAG\" =~ ^([Tt]rue|1|yes|YES|true)$ ]]; then\n    exec java $JAVA_FLAGS -Xms${memM}M -Xmx${memM}M -jar \"$cand\" nogui\n  else\n    exec java $JAVA_FLAGS -Xms${memM}M -Xmx${memM}M -jar \"$cand\"\n  fi\nfi\n\necho \"[ENTRY] Kein start.sh/run.sh und kein passendes JAR gefunden. Inhalt von /mnt/server:\"\nls -la\nexit 2\nEOF\n\nchmod +x /mnt/server/entry.sh\n\necho \"[SPS-EGG] Installation abgeschlossen.\"\n",
      "container": "ghcr.io/pterodactyl/installers:debian",
      "entrypoint": "bash"
    }
  },
  "variables": [
    {
      "name": "Server-Archiv URL",
      "description": "Direkter Link zu deiner ServerPackCreator-Ausgabe (ZIP/TAR.GZ/JAR). Leer lassen, wenn du die Datei per SFTP hochlädst.",
      "env_variable": "SERVER_ARCHIVE_URL",
      "default_value": "",
      "user_viewable": true,
      "user_editable": true,
      "rules": "nullable|string|max:1000"
    },
    {
      "name": "EULA akzeptieren",
      "description": "Setzt eula.txt automatisch auf true.",
      "env_variable": "EULA",
      "default_value": "true",
      "user_viewable": true,
      "user_editable": true,
      "rules": "required|string|in:true,false,True,False,1,0,yes,no,YES,NO"
    },
    {
      "name": "JAVA Flags",
      "description": "Zusätzliche JVM-Flags. Leer lassen für sinnvolle Defaults (Aikar).",
      "env_variable": "JAVA_FLAGS",
      "default_value": "",
      "user_viewable": true,
      "user_editable": true,
      "rules": "nullable|string|max:1000"
    },
    {
      "name": "JAR-Datei (optional)",
      "description": "Falls du das exakte JAR vorgeben willst (z. B. server.jar oder fabric-server-launch.jar).",
      "env_variable": "SERVER_JARFILE",
      "default_value": "",
      "user_viewable": true,
      "user_editable": true,
      "rules": "nullable|string|max:200"
    },
    {
      "name": "Nogui verwenden",
      "description": "Mit nogui starten (true/false).",
      "env_variable": "USE_NOGUI",
      "default_value": "true",
      "user_viewable": true,
      "user_editable": true,
      "rules": "required|string|in:true,false,True,False,1,0,yes,no,YES,NO"
    }
  ]
}
JSON

cat > "$WORKDIR/README.txt" <<'TXT'
Wie geht's weiter?

1) Pterodactyl Panel -> Admin -> Nests -> 'Import Egg' -> Datei: egg-sps.json
2) Beim Server:
   - Docker Image passend wählen (Java 17 oder 21 üblich)
   - Optional SERVER_ARCHIVE_URL setzen (direkter Link zur ZIP/TAR.GZ/JAR)
   - Alternativ Datei per SFTP in /mnt/server hochladen
3) Starten. Das Egg erzeugt /mnt/server/entry.sh und nutzt start.sh oder erkennt automatisch das JAR.

Hinweis: Eggs können nicht vom Node/Wings via Shell importiert werden. Der Import erfolgt über das Panel (UI).
TXT

echo "[✔] Fertig. Dateien liegen in: $WORKDIR"
