# prlapp config

# VM name in Parallels Desktop
PRLAPP_VM="macOS"

# Default snapshot used by: ./prlapp.sh AutoSend.app
PRLAPP_SNAPSHOT_NAME="分发版"

# Shared folder root inside the guest
PRLAPP_SHARED_HOME="/Volumes/My Shared Files/Home"

# Search order used when only one argument is provided
PRLAPP_DEFAULT_FOLDERS=(
  "Downloads"
  "AppData"
  "Documents"
)
