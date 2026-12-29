#!/bin/sh

ROOT=$(dirname "$0")

# LUAJIT="$ROOT/deps/luajit/src/luajit"
LUAJIT=luajit

if [ "$1" = "--luajit" ]; then
	LUAJIT=$2
	shift 2
fi

if [ "$1" = "--gdb" ]; then
	shift 1
	exec gdb --args "$LUAJIT" $LUAJIT_ARGS "$ROOT/bin/tal" "$@"
elif [ "$1" = "--valgrind" ]; then
	shift 1
	exec valgrind --tool=memcheck --track-origins=yes "$LUAJIT" $LUAJIT_ARGS "$ROOT/bin/tal" "$@"
elif [ "$1" = "--helgrind" ]; then
	shift 1
	exec valgrind --tool=helgrind "$LUAJIT" $LUAJIT_ARGS "$ROOT/bin/tal" "$@"
else
	exec "$LUAJIT" $LUAJIT_ARGS "$ROOT/bin/tal" "$@"
fi

