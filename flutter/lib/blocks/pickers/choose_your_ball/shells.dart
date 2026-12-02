/// Original finishes for the Flutter edition, with a base, enamel and inlay for each shell.
class BallShell {
  const BallShell(
    this.name,
    this.finish,
    this.base,
    this.enamel,
    this.inlay,
    this.pattern,
  );
  final String name, finish;
  final int base, enamel, inlay, pattern;
}

const ballShells = [
  BallShell('VESPER', 'OXIDIZED COPPER', 0x583331, 0xbd6b4a, 0x61c1a2, 0),
  BallShell('BASALT', 'VOLCANIC GLASS', 0x1e252b, 0x48575d, 0xf4c486, 1),
  BallShell('ARCLIGHT', 'CAST RESIN', 0x283a60, 0x566bb1, 0xf0aa79, 2),
  BallShell('GLAZE', 'FIRED CERAMIC', 0x536754, 0x8ab9a5, 0xf9ddad, 3),
  BallShell('LOOM', 'CARBON WEAVE', 0x3d2f40, 0x846c84, 0xdab7ad, 4),
  BallShell('SINTER', 'PRESSED ALLOY', 0x493e34, 0xa6a477, 0xe1d7a9, 5),
  BallShell('SILT', 'MATTE STONE', 0x625b53, 0xab9987, 0x2f6365, 1),
  BallShell('VORTEX', 'ANODIZED TITANIUM', 0x252e42, 0x397077, 0x97e1d2, 4),
  BallShell('MICA', 'LAMINATED MICA', 0x614847, 0xd7a693, 0xf5d3a4, 3),
  BallShell('HALCYON', 'SATIN ALLOY', 0x41455f, 0x747fbb, 0xaedddd, 5),
  BallShell('FENNEL', 'TINTED GLASS', 0x4a5332, 0x9aab65, 0xffd584, 2),
  BallShell('TEMPER', 'BRUSHED STEEL', 0x383e43, 0x939d98, 0xbbe4ed, 4),
  BallShell('CINDER', 'FUSED ENAMEL', 0x442929, 0xa64b37, 0xe4b979, 5),
  BallShell('DELTA', 'POLISHED BRASS', 0x554425, 0xb89353, 0x9bd7ca, 0),
  BallShell('DUSKLINE', 'VITREOUS COAT', 0x422d4a, 0x824f84, 0xc1abd9, 1),
  BallShell('QUARTZ', 'FROSTED CRYSTAL', 0x63617b, 0xb9bacb, 0xecf2e3, 5),
  BallShell('ATLAS', 'ETCHED ZINC', 0x33434d, 0x79918e, 0xe2c4a2, 3),
  BallShell('TIDAL', 'MOLDED GLASS', 0x183c43, 0x2a7b90, 0x99d7d9, 0),
  BallShell('CLAY', 'BURNISHED CLAY', 0x6d382e, 0xa95f53, 0xeab67d, 4),
  BallShell('ODYSSEY', 'COBALT ALLOY', 0x283249, 0x465c8b, 0xe1d0a1, 1),
  BallShell('SAGE', 'MINERAL GLAZE', 0x536052, 0x849c82, 0xede0bf, 2),
  BallShell('MERIDIAN', 'LAYERED RESIN', 0x584244, 0x916465, 0xedd2b7, 3),
  BallShell('VELUM', 'PEARL LACQUER', 0x655272, 0xcbabc5, 0xe8dec5, 4),
  BallShell('BRUME', 'FROSTED ALLOY', 0x414b58, 0x819fb6, 0xdbdbc2, 5),
  BallShell('RUSSET', 'FIRED COPPER', 0x5e372b, 0x984d2c, 0xf0c089, 2),
  BallShell('NIMBUS', 'BLUE PORCELAIN', 0x2b4950, 0x6598a4, 0xeaf4d0, 0),
];
