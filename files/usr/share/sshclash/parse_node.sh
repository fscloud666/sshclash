#!/bin/sh
# Parse a single proxy URI (vless://, hy2://, hysteria2://, trojan://, ss://)
# into a Mihomo YAML proxy item and append to /etc/sshclash/providers/custom.yaml.
# Pure POSIX sh + awk (BusyBox compatible, zero external dependencies).

CUSTOM_FILE="/etc/sshclash/providers/custom.yaml"
URI="$1"

[ -n "$URI" ] || {
	echo "ERROR: 节点链接不能为空"
	exit 1
}

urldecode() {
	printf '%s' "$1" | awk '
	BEGIN {
		for (i = 0; i < 256; i++) hex[sprintf("%02X", i)] = sprintf("%c", i)
		for (i = 0; i < 256; i++) hex[sprintf("%02x", i)] = sprintf("%c", i)
	}
	{
		s = $0
		gsub(/\+/, " ", s)
		out = ""
		while (match(s, /%[0-9A-Fa-f][0-9A-Fa-f]/)) {
			out = out substr(s, 1, RSTART - 1) hex[substr(s, RSTART + 1, 2)]
			s = substr(s, RSTART + 3)
		}
		print out s
	}'
}

get_param() {
	printf '%s' "$1" | awk -v k="$2" -F'&' '
	{
		for (i = 1; i <= NF; i++) {
			idx = index($i, "=")
			if (idx > 0 && substr($i, 1, idx - 1) == k) {
				print substr($i, idx + 1)
				exit
			}
		}
	}'
}

append_proxy_yaml() {
	local yaml_block="$1"
	mkdir -p "$(dirname "$CUSTOM_FILE")"
	if [ ! -s "$CUSTOM_FILE" ] || grep -q "^proxies:[[:space:]]*\[\]" "$CUSTOM_FILE" 2>/dev/null; then
		printf "proxies:\n" > "$CUSTOM_FILE"
	fi
	printf "%s\n" "$yaml_block" >> "$CUSTOM_FILE"
}

SCHEME="${URI%%://*}"
REST="${URI#*://}"

NAME=""
case "$REST" in
	*#*)
		NAME="$(urldecode "${REST#*#}")"
		REST="${REST%%#*}"
		;;
esac
[ -n "$NAME" ] || NAME="${SCHEME}-$(date +%H%M%S)"
NAME="$(printf '%s' "$NAME" | tr -d '"'\''\r\n')"

QUERY=""
case "$REST" in
	*\?*)
		QUERY="${REST#*\?}"
		REST="${REST%%\?*}"
		;;
esac

case "$SCHEME" in
	vless)
		UUID="${REST%%@*}"
		HOSTPORT="${REST#*@}"
		SERVER="${HOSTPORT%:*}"
		PORT="${HOSTPORT##*:}"
		PORT="${PORT%%/*}"

		SNI="$(urldecode "$(get_param "$QUERY" sni)")"
		PBK="$(urldecode "$(get_param "$QUERY" pbk)")"
		SID="$(urldecode "$(get_param "$QUERY" sid)")"
		FP="$(urldecode "$(get_param "$QUERY" fp)")"
		FLOW="$(urldecode "$(get_param "$QUERY" flow)")"
		NET="$(urldecode "$(get_param "$QUERY" type)")"
		SEC="$(urldecode "$(get_param "$QUERY" security)")"
		WSPATH="$(urldecode "$(get_param "$QUERY" path)")"
		WSHOST="$(urldecode "$(get_param "$QUERY" host)")"

		[ -n "$NET" ] || NET="tcp"
		[ -n "$FP" ] || FP="chrome"

		BLOCK="  - name: \"$NAME\"
    type: vless
    server: $SERVER
    port: $PORT
    uuid: $UUID
    udp: true
    network: $NET"

		[ -n "$FLOW" ] && BLOCK="$BLOCK
    flow: $FLOW"

		if [ "$SEC" = "reality" ] || [ -n "$PBK" ]; then
			BLOCK="$BLOCK
    tls: true
    servername: ${SNI:-$SERVER}
    client-fingerprint: $FP
    reality-opts:
      public-key: $PBK"
			[ -n "$SID" ] && BLOCK="$BLOCK
      short-id: $SID"
		elif [ "$SEC" = "tls" ]; then
			BLOCK="$BLOCK
    tls: true
    servername: ${SNI:-$SERVER}
    client-fingerprint: $FP"
		fi

		if [ "$NET" = "ws" ]; then
			BLOCK="$BLOCK
    ws-opts:
      path: \"${WSPATH:-/}\""
			[ -n "$WSHOST" ] && BLOCK="$BLOCK
      headers:
        Host: $WSHOST"
		fi

		append_proxy_yaml "$BLOCK"
		echo "已添加节点: $NAME ($SERVER:$PORT)"
		;;

	hy2|hysteria2)
		PASS="$(urldecode "${REST%%@*}")"
		HOSTPORT="${REST#*@}"
		SERVER="${HOSTPORT%:*}"
		PORT="${HOSTPORT##*:}"
		PORT="${PORT%%/*}"

		SNI="$(urldecode "$(get_param "$QUERY" sni)")"
		INSECURE="$(get_param "$QUERY" insecure)"
		OBFS="$(urldecode "$(get_param "$QUERY" obfs)")"
		OBFS_PW="$(urldecode "$(get_param "$QUERY" obfs-password)")"

		BLOCK="  - name: \"$NAME\"
    type: hysteria2
    server: $SERVER
    port: $PORT
    password: \"$PASS\"
    sni: ${SNI:-$SERVER}"
		[ "$INSECURE" = "1" ] && BLOCK="$BLOCK
    skip-cert-verify: true"
		if [ -n "$OBFS" ]; then
			BLOCK="$BLOCK
    obfs: $OBFS
    obfs-password: \"$OBFS_PW\""
		fi

		append_proxy_yaml "$BLOCK"
		echo "已添加节点: $NAME ($SERVER:$PORT)"
		;;

	trojan)
		PASS="$(urldecode "${REST%%@*}")"
		HOSTPORT="${REST#*@}"
		SERVER="${HOSTPORT%:*}"
		PORT="${HOSTPORT##*:}"
		PORT="${PORT%%/*}"

		SNI="$(urldecode "$(get_param "$QUERY" sni)")"
		INSECURE="$(get_param "$QUERY" allowInsecure)"

		BLOCK="  - name: \"$NAME\"
    type: trojan
    server: $SERVER
    port: $PORT
    password: \"$PASS\"
    udp: true
    sni: ${SNI:-$SERVER}"
		[ "$INSECURE" = "1" ] && BLOCK="$BLOCK
    skip-cert-verify: true"

		append_proxy_yaml "$BLOCK"
		echo "已添加节点: $NAME ($SERVER:$PORT)"
		;;

	ss)
		case "$REST" in
			*@*)
				USERINFO="${REST%%@*}"
				HOSTPORT="${REST#*@}"
				case "$USERINFO" in
					*:*) DECODED="$USERINFO" ;;
					*)   DECODED="$(printf '%s' "$USERINFO" | base64 -d 2>/dev/null || printf '%s==' "$USERINFO" | base64 -d 2>/dev/null)" ;;
				esac
				;;
			*)
				FULL="$(printf '%s' "$REST" | base64 -d 2>/dev/null || printf '%s==' "$REST" | base64 -d 2>/dev/null)"
				DECODED="${FULL%%@*}"
				HOSTPORT="${FULL#*@}"
				;;
		esac
		METHOD="${DECODED%%:*}"
		PASS="${DECODED#*:}"
		SERVER="${HOSTPORT%:*}"
		PORT="${HOSTPORT##*:}"
		PORT="${PORT%%/*}"

		BLOCK="  - name: \"$NAME\"
    type: ss
    server: $SERVER
    port: $PORT
    cipher: $METHOD
    password: \"$PASS\"
    udp: true"

		append_proxy_yaml "$BLOCK"
		echo "已添加节点: $NAME ($SERVER:$PORT)"
		;;

	*)
		echo "ERROR: 不支持的协议 '$SCHEME'"
		exit 1
		;;
esac
