#!/bin/bash
# automated_dlwp_comparison.sh

TRACE="dpc3_traces/619.lbm_s-2676B.champsimtrace.xz"
WARMUP=10000000
SIM=50000000

# Unique Result Directory Setup
TRACE_NAME=$(basename $TRACE | cut -d'.' -f1)
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
RESULT_DIR="$PWD/results/${TRACE_NAME}_${TIMESTAMP}"
mkdir -p "$RESULT_DIR"

echo "==============================================="
echo "   Starting Automated DLWP Benchmark (500M)    "
echo "   Result Dir: $RESULT_DIR"
echo "==============================================="

# Configure to Baseline (Disable DLWP)
echo "[1/4] Compiling Standard NRU (SRRIP) Baseline..."
sed -i 's/#define ENABLE_DLWP 1/#define ENABLE_DLWP 0/g' inc/champsim.h
./build_champsim.sh bimodal no no no no srrip 1
mv bin/bimodal-no-no-no-no-srrip-1core bin/baseline-1core

# Configure to DLWP (Enable DLWP)
echo "[2/4] Compiling Decoupled Last-Write Predictor..."
sed -i 's/#define ENABLE_DLWP 0/#define ENABLE_DLWP 1/g' inc/champsim.h
./build_champsim.sh bimodal no no no no srrip 1
mv bin/bimodal-no-no-no-no-srrip-1core bin/dlwp-1core

# Run Baseline
echo "[3/4] Running Baseline Simulation..."
./bin/baseline-1core -warmup_instructions $WARMUP -simulation_instructions $SIM -traces $TRACE > $RESULT_DIR/baseline_out.txt
BASE_IPC=$(grep "cumulative IPC" $RESULT_DIR/baseline_out.txt | tail -1 | awk '{print $5}')
BASE_LLC_LAT=$(grep "LLC AVERAGE MISS LATENCY" $RESULT_DIR/baseline_out.txt | tail -1 | awk '{print $5}')
BASE_MTPS=$(grep "Off-chip DRAM Size.*Data Rate:" $RESULT_DIR/baseline_out.txt | awk '{print $12}')

# Run DLWP
echo "[4/4] Running DLWP Simulation..."
./bin/dlwp-1core -warmup_instructions $WARMUP -simulation_instructions $SIM -traces $TRACE > $RESULT_DIR/dlwp_out.txt
DLWP_IPC=$(grep "cumulative IPC" $RESULT_DIR/dlwp_out.txt | tail -1 | awk '{print $5}')
DLWP_LLC_LAT=$(grep "LLC AVERAGE MISS LATENCY" $RESULT_DIR/dlwp_out.txt | tail -1 | awk '{print $5}')
DLWP_MTPS=$(grep "Off-chip DRAM Size.*Data Rate:" $RESULT_DIR/dlwp_out.txt | awk '{print $12}')

# Extract LWP Stats
LWP_PRED=$(grep "LWP Predictions" $RESULT_DIR/dlwp_out.txt | awk '{print $3}')
LWP_PROACTIVE=$(grep "Proactive Writebacks" $RESULT_DIR/dlwp_out.txt | awk '{print $3}')
LWP_FALSE_POS=$(grep "LWP False Positives" $RESULT_DIR/dlwp_out.txt | awk '{print $4}')

# Math
IMPROVEMENT=$(awk -v b=$BASE_IPC -v d=$DLWP_IPC 'BEGIN { if (b>0) printf "%.5f", ((d-b)/b)*100; else print "0" }')

# Report Generation
REPORT="$RESULT_DIR/improvement_report.txt"
echo "==========================================================" > $REPORT
echo "             DLWP IMPROVEMENT PERCENTAGE                  " >> $REPORT
echo "==========================================================" >> $REPORT
echo "Timestamp:        $TIMESTAMP" >> $REPORT
echo "Trace Execution:  $TRACE" >> $REPORT
echo "Total Cycles:     $SIM" >> $REPORT
echo "----------------------------------------------------------" >> $REPORT
echo "BASELINE METRICS:" >> $REPORT
echo "  IPC:            $BASE_IPC" >> $REPORT
echo "  LLC Miss Lat:   $BASE_LLC_LAT cycles" >> $REPORT
echo "  DRAM Speed:     $BASE_MTPS MT/s" >> $REPORT
echo "----------------------------------------------------------" >> $REPORT
echo "DLWP/LWPG METRICS:" >> $REPORT
echo "  IPC:            $DLWP_IPC" >> $REPORT
echo "  LLC Miss Lat:   $DLWP_LLC_LAT cycles" >> $REPORT
echo "  DRAM Speed:     $DLWP_MTPS MT/s" >> $REPORT
echo "----------------------------------------------------------" >> $REPORT
echo "LWP PREDICTOR STATS:" >> $REPORT
echo "  Total Predictions:     $LWP_PRED" >> $REPORT
echo "  Proactive Writebacks:  $LWP_PROACTIVE (DRAM Writes)" >> $REPORT
echo "  False Positives:       $LWP_FALSE_POS (Wrong Final Writes)" >> $REPORT
echo "----------------------------------------------------------" >> $REPORT
echo "Net IPC Improvement:  +$IMPROVEMENT %" >> $REPORT
echo "==========================================================" >> $REPORT

cat $REPORT