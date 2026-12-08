import pandas as pd
import matplotlib.pyplot as plt
import numpy as np

# Load telemetry data
try:
    df = pd.read_csv('side_channel_telemetry.csv')
except FileNotFoundError:
    print("Error: side_channel_telemetry.csv not found.")
    exit(1)

# Clean and convert data (handles any residual 'X' string values from uninitialized states)
df['Switching_Activity'] = pd.to_numeric(df['Switching_Activity'], errors='coerce').fillna(0)
df['Time_ns'] = pd.to_numeric(df['Time_ns'], errors='coerce').fillna(0)
df['Opcode'] = pd.to_numeric(df['Opcode'], errors='coerce').fillna(0)

# Map F1 Controller Opcodes to their text equivalents
opcode_map = {
    1: 'LOAD0', 2: 'LOAD1', 3: 'STORE0', 4: 'STORE1',
    5: 'VADD', 6: 'VMUL', 7: 'NTT', 8: 'INTT', 9: 'AUTO'
}
df['Operation'] = df['Opcode'].map(opcode_map).fillna('IDLE/OTHER')

# Initialize Plot
plt.figure(figsize=(12, 6))

# Map unique operations to colors
operations = df['Operation'].unique()
colors = plt.cm.get_cmap('tab10', len(operations))

# Scatter plot each operation to show distinct clustering
for i, op in enumerate(operations):
    subset = df[df['Operation'] == op]
    # Filter out IDLE states for cleaner visualization of active math
    if op != 'IDLE/OTHER':
        plt.scatter(subset['Time_ns'], subset['Switching_Activity'], 
                    label=op, color=colors(i), s=15, alpha=0.8)

# Overlay a faint line to show chronological execution flow
plt.plot(df['Time_ns'], df['Switching_Activity'], color='gray', alpha=0.3, linewidth=0.5)

# Formatting
plt.title('FHE Side-Channel Telemetry: Datapath Switching Activity vs. Time', fontsize=14, pad=15)
plt.xlabel('Execution Time (ns)', fontsize=12)
plt.ylabel('Hamming Distance (Switching Activity)', fontsize=12)
plt.legend(title='FHE Primitive', bbox_to_anchor=(1.02, 1), loc='upper left')
plt.grid(True, linestyle='--', alpha=0.5)
plt.tight_layout()

# Save the artifact
plt.savefig('side_channel_profile.png', dpi=300, bbox_inches='tight')
print("Telemetry profile successfully generated: side_channel_profile.png")
