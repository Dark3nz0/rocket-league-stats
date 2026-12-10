# Dotenv reader shared by session.sh and api.sh. Source it; never `. .env` (shell sourcing differs from docker compose).
# Values are read literally: no shell evaluation, no command substitution. bash 3.2 compatible.

# _dotenv_parse LINE -> sets P_KIND (skip|bad|unbalanced|kv), P_KEY, P_VAL
_dotenv_parse() {
  local l="$1" k v q rest
  P_KIND=skip; P_KEY=""; P_VAL=""
  l="${l%$'\r'}"
  l="${l#"${l%%[![:space:]]*}"}"
  case "$l" in ""|"#"*) return 0;; esac
  case "$l" in "export"[[:space:]]*) l="${l#export}"; l="${l#"${l%%[![:space:]]*}"}";; esac
  case "$l" in *=*) ;; *) P_KIND=bad; return 0;; esac
  k="${l%%=*}"; v="${l#*=}"
  k="${k%"${k##*[![:space:]]}"}"
  case "$k" in ""|[!A-Za-z_]*|*[!A-Za-z0-9_]*) P_KIND=bad; return 0;; esac
  P_KEY="$k"; P_KIND=kv
  v="${v#"${v%%[![:space:]]*}"}"
  q="${v:0:1}"
  if [ "$q" = '"' ] || [ "$q" = "'" ]; then
    rest="${v:1}"
    case "$rest" in
      *"$q"*) P_VAL="${rest%%"$q"*}";;
      *) P_KIND=unbalanced; P_VAL="$v";;
    esac
    return 0
  fi
  case "$v" in " #"*|"	#"*|"#"*) v="";; esac
  v="${v%% #*}"; v="${v%%	#*}"
  P_VAL="${v%"${v##*[![:space:]]}"}"
}

# load_dotenv [FILE]: export KEY=VALUE pairs; variables already in the environment win (like compose).
load_dotenv() {
  local f="${1:-.env}" line
  [ -f "$f" ] || return 0
  while IFS= read -r line || [ -n "$line" ]; do
    _dotenv_parse "$line"
    case "$P_KIND" in kv|unbalanced) ;; *) continue;; esac
    [ -z "${!P_KEY+x}" ] || continue
    export "$P_KEY=$P_VAL"
  done < "$f"
}

# dotenv_lint [FILE]: print one problem per line (line numbers and key names only, never values).
dotenv_lint() {
  local f="${1:-.env}" line n=0 seen="|"
  [ -f "$f" ] || return 0
  while IFS= read -r line || [ -n "$line" ]; do
    n=$((n + 1))
    _dotenv_parse "$line"
    case "$P_KIND" in
      bad) echo "line $n is not KEY=VALUE or a comment"; continue;;
      unbalanced) echo "line $n ($P_KEY) has an unbalanced quote";;
      kv) ;;
      *) continue;;
    esac
    case "$seen" in *"|$P_KEY|"*) echo "line $n: duplicate key $P_KEY";; esac
    seen="$seen$P_KEY|"
    if [ "$P_KEY" = DISCORD_ALLOWED_USERS ] && [ -n "$P_VAL" ]; then
      case "$P_VAL" in
        *[!0-9,]*|,*|*,|*,,*)
          echo "line $n: DISCORD_ALLOWED_USERS must be comma-separated digits; shape: $(printf '%s' "$P_VAL" | sed -e 's/[0-9][0-9]*/9/g' -e 's/[A-Za-z_][A-Za-z0-9_]*/a/g' -e 's/[^9a,]/?/g')";;
      esac
    fi
  done < "$f"
}
