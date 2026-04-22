#!/usr/bin/env bash

set -e

usage() {
  echo "Usage: ./run_tb.sh [--debug] [--runfor <time>] <tb_name|tb_name.sv>"
  echo
  echo "Examples:"
  echo "  ./run_tb.sh tb_prbs"
  echo "  ./run_tb.sh --debug tb_prbs"
  echo "  ./run_tb.sh --debug tb_prbs.sv"
  echo "  ./run_tb.sh --debug --runfor 10us tb_prbs"
}

DEBUG=0
RUNFOR=""
TOP=""

while [ $# -gt 0 ]; do
  case "$1" in
    --debug)
      DEBUG=1
      shift
      ;;
    --runfor)
      shift
      if [ $# -eq 0 ]; then
        echo "ERROR: --runfor requires a time argument"
        usage
        exit 1
      fi
      RUNFOR=$1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    -*)
      echo "ERROR: Unknown option '$1'"
      usage
      exit 1
      ;;
    *)
      if [ -n "$TOP" ]; then
        echo "ERROR: Multiple testbench names provided"
        usage
        exit 1
      fi
      TOP=$1
      shift
      ;;
  esac
done

if [ -z "$TOP" ]; then
  echo "ERROR: No testbench specified"
  usage
  exit 1
fi

TOP=${TOP%.sv}

echo "========================================"
echo " Running testbench: $TOP"
echo "========================================"

if [ "$DEBUG" -eq 1 ]; then
  echo " Mode: debug"
else
  echo " Mode: batch"
fi

if [ -n "$RUNFOR" ]; then
  echo " Run for: $RUNFOR"
fi

COMMON_SV_TOP=$TOP \
COMMON_SV_DEBUG=$DEBUG \
COMMON_SV_RUNFOR=$RUNFOR \
vivado -mode batch -source tb/sim/run.tcl
