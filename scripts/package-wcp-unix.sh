
#!/usr/bin/env bash
set -euo pipefail

STAGE_EC="${1:?ARM64EC stage required}"
STAGE_WO="${2:?WOW64 stage required}"
UNIX_DIR="${3:?UnixLib directory required}"
VERSION_NAME="${4:?Version name required}"
OUTPUT_DIR="${5:-dist}"

for f in \
    "$UNIX_DIR/libarm64ecfex.so" \
    "$UNIX_DIR/libwow64fex.so"; do
    if [[ ! -f "$f" ]]; then
        echo "Missing UnixLib: $f" >&2
        exit 1
    fi
done

DLL_EC="$(find "$STAGE_EC" -type f -name '*.dll' -print -quit)"
DLL_WO="$(find "$STAGE_WO" -type f -name '*.dll' -print -quit)"

if [[ -z "$DLL_EC" || -z "$DLL_WO" ]]; then
    echo "Missing FEXCore Windows DLLs" >&2
    exit 1
fi

FULL_VERSION_NAME="FEXCore-${VERSION_NAME}-unix"

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

PACKAGE_DIR="$WORK_DIR/final_package"

mkdir -p \
    "$PACKAGE_DIR/system32" \
    "$PACKAGE_DIR/aarch64-unix"

# Copy the matching Windows DLLs.
cp "$DLL_EC" "$PACKAGE_DIR/system32/libarm64ecfex.dll"
cp "$DLL_WO" "$PACKAGE_DIR/system32/libwow64fex.dll"

# Copy the Android Bionic UnixLibs.
cp "$UNIX_DIR/libarm64ecfex.so" \
   "$PACKAGE_DIR/aarch64-unix/libarm64ecfex.so"

cp "$UNIX_DIR/libwow64fex.so" \
   "$PACKAGE_DIR/aarch64-unix/libwow64fex.so"

chmod 0755 "$PACKAGE_DIR/aarch64-unix/"*.so

if command -v llvm-strip >/dev/null 2>&1; then
    llvm-strip --strip-all "$PACKAGE_DIR/system32/"*.dll
fi

# Winlator component installation manifest.
cat > "$PACKAGE_DIR/profile.json" <<EOF
{
  "type": "FEXCore",
  "versionName": "${FULL_VERSION_NAME}",
  "versionCode": 0,
  "description": "FEXCore ${VERSION_NAME} for Android with Bionic UnixLibs",
  "files": [
    {
      "source": "system32/libarm64ecfex.dll",
      "target": "\${system32}/libarm64ecfex.dll"
    },
    {
      "source": "system32/libwow64fex.dll",
      "target": "\${system32}/libwow64fex.dll"
    },
    {
      "source": "aarch64-unix/libarm64ecfex.so",
      "target": "\${libdir}/wine/aarch64-unix/libarm64ecfex.so"
    },
    {
      "source": "aarch64-unix/libwow64fex.so",
      "target": "\${libdir}/wine/aarch64-unix/libwow64fex.so"
    }
  ]
}
EOF

mkdir -p "$OUTPUT_DIR"
OUTPUT_DIR="$(cd "$OUTPUT_DIR" && pwd)"

WCP_PATH="$OUTPUT_DIR/${FULL_VERSION_NAME}.wcp"

# XZ-compressed tar archive, supported by Ludashi's importer.
(
    cd "$PACKAGE_DIR"
    tar -cJf "$WCP_PATH" profile.json system32 aarch64-unix
)

echo "Created: $WCP_PATH"
echo "Contents:"
tar -tf "$WCP_PATH"

