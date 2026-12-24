#!/usr/bin/env bash
# ============================================================
#   Transferência: instalador (Zorin OS / Ubuntu / Debian)
#   Arquivos e textos entre o PC e o celular pela rede de casa
#
#   Uso:  ./install.sh [-y]        (NAO rode com sudo)
# ============================================================
set -uo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_ID=arasaka-uplink
DATA="${XDG_DATA_HOME:-$HOME/.local/share}/$APP_ID"
BIN="$HOME/.local/bin"
APPS="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
ICONS="${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor/scalable/apps"
YES=0
for a in "$@"; do
  case "$a" in
    -y|--yes) YES=1 ;;
    -h|--help) sed -n '2,8p' "$0"; exit 0 ;;
    *) echo "Opcao desconhecida: $a"; exit 1 ;;
  esac
done

R=$'\e[38;2;163;166;255m'; RH=$'\e[38;2;255;122;122m'; W=$'\e[38;2;241;241;246m'; G=$'\e[38;2;129;130;152m'; B=$'\e[1m'; N=$'\e[0m'
STEP=0
step() { STEP=$((STEP + 1)); printf '\n%s%s[%02d]%s %s%s%s\n' "$R" "$B" "$STEP" "$N" "$W$B" "$*" "$N"; }
ok()   { printf '     %s■%s %s\n' "$R" "$N" "$*"; }
info() { printf '     %s›%s %s\n' "$R" "$N" "$*"; }
warn() { printf '     %s!! %s%s\n' "$RH" "$*" "$N"; }
die()  { printf '\n%s!! %s%s\n' "$RH" "$*" "$N"; exit 1; }

printf '\n%s%s   Transferência%s\n' "$R" "$B" "$N"
printf '   %sPC e celular pela rede de casa%s\n' "$G" "$N"

[ "$EUID" -eq 0 ] && die "Rode como seu usuario normal (sem sudo): ./install.sh"
[ -f "$DIR/arasaka_uplink/app.py" ] || die "Arquivos do app nao encontrados em $DIR"
command -v python3 >/dev/null || die "python3 nao encontrado"

if [ "$YES" -eq 0 ]; then
  printf '\n   Vai instalar o app (Python + Qt + gerador de QR code).\n   %sContinuar? [s/N] %s' "$W" "$N"
  read -r r
  case "$r" in s|S|y|Y|sim|SIM) ;; *) echo "Cancelado."; exit 0 ;; esac
fi

step "Pacotes do sistema"
PKGS=(adb scrcpy curl policykit-1 python3-venv python3-pip libxcb-cursor0 libxkbcommon-x11-0 libxcb-icccm4 libxcb-keysyms1 libxcb-image0
      libxcb-render-util0 libxcb-xinerama0 libxcb-shape0 libegl1 libnotify-bin)
MISSING=()
for p in "${PKGS[@]}"; do dpkg -s "$p" >/dev/null 2>&1 || MISSING+=("$p"); done
if [ ${#MISSING[@]} -gt 0 ]; then
  info "instalando: ${MISSING[*]}"
  sudo apt-get update -qq || warn "apt update falhou"
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq "${MISSING[@]}" || warn "alguns pacotes falharam"
fi

step "Ambiente Python (PySide6 / Qt 6)"
mkdir -p "$DATA"
[ -x "$DATA/venv/bin/python" ] || python3 -m venv "$DATA/venv" || die "falha ao criar o venv (falta python3-venv?)"
"$DATA/venv/bin/python" -m pip install -q --upgrade pip >/dev/null 2>&1
info "baixando PySide6 (~120 MB na primeira vez)..."
"$DATA/venv/bin/python" -m pip install -q --upgrade "PySide6-Essentials>=6.5" "qrcode>=7" "mss>=9" "Pillow>=10" "python-xlib>=0.33" "zeroconf>=0.131" || die "falha ao instalar as bibliotecas do app"
ok "PySide6 $("$DATA/venv/bin/python" -c 'import PySide6; print(PySide6.__version__)')"

step "Espelhamento do celular (scrcpy oficial)"
# o scrcpy do Ubuntu (1.25) mostra a tela do Android 14 mas nao toca nela: baixa a versao oficial, conferida pelo SHA-256
SCRCPY_VER=v5.0.1
SCRCPY_SHA=9f969d30cc574816077edecda65719c1c70b0aee1df1ba5fa00779ac07b8fd6e
SC="$DATA/scrcpy"
if [ "$(uname -m)" != x86_64 ]; then
  warn "scrcpy oficial so para PC x86_64: fica o do sistema"
elif [ "$(cat "$SC/VERSION" 2>/dev/null)" = "$SCRCPY_VER" ] && [ -x "$SC/scrcpy" ]; then
  ok "scrcpy $SCRCPY_VER"
else
  TMP=$(mktemp -d)
  URL="https://github.com/Genymobile/scrcpy/releases/download/$SCRCPY_VER/scrcpy-linux-x86_64-$SCRCPY_VER.tar.gz"
  info "baixando o scrcpy $SCRCPY_VER (~18 MB, github.com/Genymobile/scrcpy)..."
  if curl -fsSL --retry 2 "$URL" -o "$TMP/scrcpy.tar.gz" && echo "$SCRCPY_SHA  $TMP/scrcpy.tar.gz" | sha256sum -c --quiet - 2>/dev/null; then
    mkdir -p "$TMP/x" && tar xzf "$TMP/scrcpy.tar.gz" -C "$TMP/x" --no-same-owner
    EXE=$(find "$TMP/x" -type f -name scrcpy -perm -u+x | head -1)
    if [ -n "$EXE" ] && [ -f "$(dirname "$EXE")/scrcpy-server" ]; then
      rm -rf "$SC" && mkdir -p "$SC" && cp -r "$(dirname "$EXE")"/. "$SC"/ && echo "$SCRCPY_VER" > "$SC/VERSION"
      ok "scrcpy $SCRCPY_VER (toca na tela do Android 14)"
    else
      warn "pacote do scrcpy diferente do esperado: fica o do sistema"
    fi
  else
    warn "nao consegui baixar ou conferir o scrcpy: fica o do sistema (no Android 12+ so mostra a tela)"
  fi
  rm -rf "$TMP"
fi

step "Arquivos do app"
rm -rf "$DATA/app"
mkdir -p "$DATA/app" "$BIN" "$APPS" "$ICONS"
cp -r "$DIR/arasaka_uplink" "$DATA/app/"
find "$DATA/app" -name '__pycache__' -prune -exec rm -rf {} +
cat > "$BIN/$APP_ID" <<EOS
#!/bin/sh
# Transferência launcher
export PYTHONPATH="$DATA/app\${PYTHONPATH:+:\$PYTHONPATH}"
exec "$DATA/venv/bin/python" -m arasaka_uplink "\$@"
EOS
chmod +x "$BIN/$APP_ID"
cp "$DIR/arasaka_uplink/assets/$APP_ID.svg" "$ICONS/$APP_ID.svg"
# o tema de icones Arasaka tem um icone "arasaka": uma camada na pasta pessoal evita que ele substitua este
for th in /usr/share/icons/Arasaka "$HOME/.icons/Arasaka"; do
  if [ -f "$th/index.theme" ]; then
    UT="${XDG_DATA_HOME:-$HOME/.local/share}/icons/Arasaka"
    mkdir -p "$UT/scalable/apps"
    [ -f "$UT/index.theme" ] || cp "$th/index.theme" "$UT/index.theme"
    cp "$DIR/arasaka_uplink/assets/$APP_ID.svg" "$UT/scalable/apps/$APP_ID.svg"
    break
  fi
done
cat > "$APPS/$APP_ID.desktop" <<EOS
[Desktop Entry]
Type=Application
Name=Transferência
GenericName=Transferir arquivos
Comment=Arquivos e textos entre o PC e o celular pela rede de casa
Exec="$BIN/$APP_ID"
Icon=$APP_ID
Terminal=false
Categories=Network;FileTransfer;
Keywords=celular;enviar;arquivos;fotos;transferir;qr;arasaka;uplink;
StartupWMClass=$APP_ID
EOS
update-desktop-database -q "$APPS" 2>/dev/null
gtk-update-icon-cache -q -t "${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor" 2>/dev/null
ok "atalho no menu: Transferência"


# firewall ligado (ufw): libera a porta da Transferência so para as redes locais deste PC (pede a senha)
if command -v ufw >/dev/null && grep -q "^ENABLED=yes" /etc/ufw/ufw.conf 2>/dev/null && [ "$(systemctl is-active ufw 2>/dev/null)" = active ]; then
  step "Firewall"
  NETS=$(ip -4 -o addr show scope global | grep -oE 'inet [0-9./]+' | awk '{print $2}' | python3 -c "import ipaddress,sys; print(' '.join(sorted({str(ipaddress.ip_interface(l.strip()).network) for l in sys.stdin if l.strip() and ipaddress.ip_interface(l.strip()).network.is_private})))")
  [ -n "$NETS" ] || NETS="192.168.0.0/16"
  for net in $NETS; do
    if sudo ufw allow from "$net" to any port 7099:7118 proto tcp comment "Arasaka Uplink" >/dev/null; then ok "porta liberada para a rede $net"; else warn "nao consegui liberar no firewall: abra a Transferência e use LIBERAR NO FIREWALL"; fi
  done
fi

# senha do Linux para mexer no celular: acao propria da Transferência no polkit (pede a senha do seu usuario)
step "Senha do celular (polkit)"
if sudo install -m755 "$DIR/arasaka_uplink/polkit/arasaka-uplink-auth" /usr/libexec/arasaka-uplink-auth && \
   sudo install -m644 "$DIR/arasaka_uplink/polkit/studio.arasaka.uplink.policy" /usr/share/polkit-1/actions/studio.arasaka.uplink.policy; then
  ok "a Transferência pede a sua senha antes de mexer no celular"
else
  warn "nao consegui registrar a acao do polkit: a Transferência vai pedir a senha de administrador"
fi

printf '\n%s%s ■ Pronto%s\n' "$R" "$B" "$N"
printf '   %sAbra "Transferência" no menu (ou rode: arasaka-uplink).%s\n\n' "$W" "$N"
