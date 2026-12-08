import graphviz

dot = graphviz.Digraph(comment='Internal Trust Score Mechanism', format='png')
dot.attr(rankdir='LR', splines='ortho', nodesep='0.8', ranksep='1.2', fontname='Arial')
dot.node_attr.update(shape='box', style='filled', fontname='Arial', fontsize='12')
dot.edge_attr.update(fontname='Arial', fontsize='10')

# Input signals from F1 Accelerator
with dot.subgraph(name='cluster_inputs') as inputs:
    inputs.attr(label='Accelerator Datapath (Tapped Signals)', style='dashed', color='gray', bgcolor='#f5f5f5')
    inputs.node_attr.update(fillcolor='#ffffff', shape='cds')
    inputs.node('IN_FSM', 'Control Bus\n(state, op_q, idx)')
    inputs.node('IN_RD', 'Read Bus\n(sp_rd_data)')
    inputs.node('IN_FU', 'Result Bus\n(fu_data)')
    inputs.node('IN_WR', 'Write Enable\n(sp_wr_en_raw)')

# The 4 Verification Pillars
with dot.subgraph(name='cluster_pillars') as pillars:
    pillars.attr(label='Hardware Security Hypervisor (f1_trust_monitor)', style='solid', color='#1565c0', bgcolor='#e3f2fd', penwidth='2.0')
    pillars.node_attr.update(fillcolor='#ffffff', shape='box3d')
    
    pillars.node('P1', 'Pillar 1: Structural Determinism\n- Cycle-exact FSM verification\n- Sequential index tracking')
    pillars.node('P2', 'Pillar 2: Data Integrity\n- Canonical bounds (x < 12289)\n- Spurious write detection')
    pillars.node('P3', 'Pillar 3: Algebraic Invariants\n- Shadow DMR (Add/Mul)\n- L2-Norm checks (NTT/Auto)')
    pillars.node('P4', 'Pillar 4: Side-Channel Profiler\n- Hamming Distance popcount\n- Switching activity tracker')

# Decision and Output Engines
dot.node('SCORE', 'Dynamic Trust Score Engine\n(100 -> 0 Scale)', shape='octagon', fillcolor='#fff9c4', penwidth='2.0', color='#fbc02d')
dot.node('GATE', 'Hardened Fault Gate\n(sp_wr_data_safe = 0)', shape='invhouse', fillcolor='#ffcdd2', penwidth='2.0', color='#d32f2f')
dot.node('CSV', 'Telemetry Out\n(To Host/CSV)', shape='note', fillcolor='#c8e6c9')

# Routing Inputs to Pillars
dot.edge('IN_FSM', 'P1')
dot.edge('IN_WR', 'P2')
dot.edge('IN_RD', 'P2')
dot.edge('IN_RD', 'P3')
dot.edge('IN_FU', 'P3')
dot.edge('IN_FU', 'P4')

# Routing Pillars to Decision Engines
dot.edge('P1', 'SCORE', label=' fault_trigger (-25 pts)', color='#d32f2f')
dot.edge('P2', 'SCORE', color='#d32f2f')
dot.edge('P3', 'SCORE', color='#d32f2f')
dot.edge('P4', 'CSV', label=' activity trace', color='#388e3c')

# Routing Score to Gate
dot.edge('SCORE', 'GATE', label=' Assert Quarantine\nif trigger detected', style='bold', color='#d32f2f')

dot.render('trust_mechanism_internals', cleanup=True)
print("-> Saved: trust_mechanism_internals.png")
