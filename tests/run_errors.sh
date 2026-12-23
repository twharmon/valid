#!/usr/bin/env bash
# Checks that each program in tests/errors fails to compile for the reasons it states.
#   // error: text           an error on this line contains text
#   // error-anywhere: text  some error contains text, on any line of any file
# Every error in the program itself must be expected. Set BAF to choose the compiler.
set -u
cd "$(dirname "$0")/.."
baf=${BAF:-baf}

check_file() {
	local file=$1 out status bad=0 n line text at msg
	out=$("$baf" check "$file" 2>&1)
	status=$?
	if [ $status -eq 0 ]; then
		echo "FAIL $file: compiled without an error"
		return 1
	fi
	n=0
	while IFS= read -r line; do
		n=$((n + 1))
		case $line in
		*"// error: "*)
			text=${line#*// error: }
			grep -F "$file:$n:" <<<"$out" | grep -qF -- "$text" || { echo "FAIL $file:$n: expected: $text"; bad=1; }
			;;
		*"// error-anywhere: "*)
			text=${line#*// error-anywhere: }
			grep -qF -- "$text" <<<"$out" || { echo "FAIL $file:$n: expected: $text"; bad=1; }
			;;
		esac
	done <"$file"
	while IFS= read -r msg; do
		at=${msg#*"$file":}
		at=${at%%:*}
		sed -n "${at}p" "$file" | grep -qE '// error(-anywhere)?: ' || { echo "FAIL unexpected: $msg"; bad=1; }
	done < <(grep -F "$file:" <<<"$out" | grep -F "error:")
	if [ $bad -ne 0 ]; then
		echo "$out"
		return 1
	fi
	echo "ok   $file"
}

pids=()
for file in tests/errors/*.baf; do
	check_file "$file" &
	pids+=($!)
done
failed=0
for pid in "${pids[@]}"; do
	wait "$pid" || failed=1
done
exit $failed
