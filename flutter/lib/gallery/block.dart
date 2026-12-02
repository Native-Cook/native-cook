import 'package:flutter/widgets.dart';

typedef BlockDemo = Widget Function();

class Block {
  const Block(this.slug, this.name, this.category, this.spec, this.demo);

  final String slug;
  final String name;
  final String category;
  final String spec;
  final BlockDemo demo;
}
