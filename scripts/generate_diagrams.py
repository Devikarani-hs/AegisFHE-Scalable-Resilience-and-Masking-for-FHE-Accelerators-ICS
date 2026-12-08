import graphviz

print("Generating Existing Architecture Diagram...")
# ==============================================================================
# 1. EXISTING SYSTEM DIAGRAM
# ==============================================================================
dot1 = graphviz.Digraph(comment='Existing F1 Architecture', format='png')
dot1.attr(rankdir='TB', splines='ortho', nodesep='0.8', ranksep='0.8', fontname='Arial')
dot1.node_attr.update(shape='box', style='filled', fillcolor='#ffffff', fontname='Arial', fontsize='12')
dot1.edge_attr.update(fontname='Arial', fontsize='10')

# Define Nodes
dot1.node('FSM', 'F1 STATIC CONTROLLER (FSM)\n(Blindly issues fixed-cycle commands)', fillcolor='#eeeeee')
dot1.node('DMA', 'DMA MUX')
dot1.node('SP', '16x16 SCRATCHPAD\n(1 KiB Data)', shape='cylinder', fillcolor='#e3f2fd')
dot1.node('LATCH', 'OPERAND LATCH')
dot1.node('FU', 'FUNCTIONAL UNITS (FUs)\n- f1_mod_add\n- f1_mod_mul\n- f1_negacyclic_ntt16\n- f1_automorphism16', fillcolor='#fff3e0')
dot1.node('MUX', 'RESULT MUX')

# Define Edges (Standard Datapath)
dot1.edge('FSM', 'SP', label=' Address / Ctrl')
dot1.edge('FSM', 'FU', label=' Start / Opcode')
dot1.edge('DMA', 'SP', label=' Write Data')
dot1.edge('SP', 'DMA', label=' Read Data')
dot1.edge('SP', 'LATCH', label=' Operand A')
dot1.edge('SP', 'FU', label=' Operand B / Vector Stream')
dot1.edge('LATCH', 'FU', label=' Buffered A')
dot1.edge('FU', 'MUX', label=' Unit Outputs')
dot1.edge('MUX', 'SP', label=' sp_wr_data_raw')

# Render to existing_architecture.png
dot1.render('existing_architecture', cleanup=True)
print(" -> Saved: existing_architecture.png")


print("Generating Proposed Trust Architecture Diagram...")
# ==============================================================================
# 2. PROPOSED SYSTEM DIAGRAM (WITH TRUST SCORE)
# ==============================================================================
dot2 = graphviz.Digraph(comment='Proposed Trust Architecture', format='png')
dot2.attr(rankdir='TB', splines='ortho', nodesep='0.8', ranksep='0.8', fontname='Arial')
dot2.node_attr.update(shape='box', style='filled', fillcolor='#ffffff', fontname='Arial', fontsize='12')
dot2.edge_attr.update(fontname='Arial', fontsize='10')

# Define Base Architecture Nodes
dot2.node('FSM', 'F1 STATIC CONTROLLER (FSM)\n(Issues commands & controls state)', fillcolor='#eeeeee')
dot2.node('DMA', 'DMA MUX')
dot2.node('SP', '16x16 SCRATCHPAD\n(Zero-Initialized)', shape='cylinder', fillcolor='#e3f2fd')
dot2.node('LATCH', 'OPERAND LATCH')
dot2.node('FU', 'FUNCTIONAL UNITS (FUs)\n- f1_mod_add\n- f1_mod_mul\n- f1_negacyclic_ntt16\n- f1_automorphism16', fillcolor='#fff3e0')
dot2.node('MUX', 'RESULT MUX')

# Define the Security Hypervisor Subgraph
with dot2.subgraph(name='cluster_trust') as c:
    c.attr(label='f1_trust_monitor (Hardware Security Hypervisor)', style='dashed', color='#d32f2f', bgcolor='#ffebee', fontname='Arial', fontsize='14', fontcolor='#d32f2f')
    c.node('MON', '1. FSM & Schedule Checker\n2. Canonical Z_q Bounds Checker\n3. Shadow DMR & Invariant Math\n4. Side-Channel Telemetry Profiler', fillcolor='#ffffff')
    c.node('GATE', 'HARDENED FAULT GATE\n(Zero-masks output on fault)', fillcolor='#ffcdd2')
    c.edge('MON', 'GATE', label=' fault_trigger', color='#d32f2f', fontcolor='#d32f2f', style='bold')

dot2.node('SYNC', 'OUTPUT SYNDROME\n- Trust Score (0-100)\n- Trust Flags (4-bit)\n- Switching Activity (CSV)', shape='note', fillcolor='#c8e6c9')

# Define Standard Edges
dot2.edge('FSM', 'SP', label=' Address')
dot2.edge('FSM', 'FU', label=' Start / Opcode')
dot2.edge('DMA', 'SP', label=' Write')
dot2.edge('SP', 'DMA', label=' Read')
dot2.edge('SP', 'LATCH', label=' Operand A')
dot2.edge('SP', 'FU', label=' Operand B')
dot2.edge('LATCH', 'FU', label=' Buffered A')
dot2.edge('FU', 'MUX', label=' Unit Outputs')

# Define Security Integration Edges
dot2.edge('FSM', 'MON', label=' state, op_q, idx', style='dotted', color='blue', fontcolor='blue')
dot2.edge('SP', 'MON', label=' sp_rd_data\n(Passive Snoop)', style='dotted', color='blue', fontcolor='blue')
dot2.edge('MUX', 'MON', label=' fu_data\n(Passive Snoop)', style='dotted', color='blue', fontcolor='blue')

dot2.edge('MUX', 'GATE', label=' sp_wr_data_raw')
dot2.edge('FSM', 'GATE', label=' sp_wr_en_raw')

dot2.edge('GATE', 'SP', label=' sp_wr_data_safe\n sp_wr_en_safe', color='#d32f2f', penwidth='2.0', fontcolor='#d32f2f')
dot2.edge('MON', 'SYNC', label=' telemetry_out', color='green', fontcolor='green', style='bold')

# Render to proposed_trust_architecture.png
dot2.render('proposed_trust_architecture', cleanup=True)
print(" -> Saved: proposed_trust_architecture.png")
print("Done! Both diagrams are ready for your paper.")
