import { blocks, categoryGroups, type Block } from './registry';

// The parent → child category → blocks tree of the website, built from the generated registry.
// Categories with no block in this app are left out, and so are parents left empty by that.

export type TreeCategory = {
  id: string;
  name: string;
  /** The `category` string the registry's blocks carry. */
  title: string;
  groupId: string;
  groupName: string;
  blocks: Block[];
};

export type TreeGroup = {
  id: string;
  name: string;
  categories: TreeCategory[];
  count: number;
};

const byTitle = new Map<string, Block[]>();
for (const block of blocks) {
  const list = byTitle.get(block.category);
  if (list) list.push(block);
  else byTitle.set(block.category, [block]);
}

const grouped = categoryGroups.map((group) => ({
  id: group.id,
  name: group.name,
  categories: group.categories.map((category) => ({
    ...category,
    groupId: group.id,
    groupName: group.name,
    blocks: byTitle.get(category.title) ?? [],
  })),
}));

// A block whose category the tree doesn't name still shows, under Other.
const known = new Set(categoryGroups.flatMap((group) => group.categories.map((c) => c.title)));
const strays = [...byTitle.keys()].filter((title) => !known.has(title));
if (strays.length > 0) {
  grouped.push({
    id: 'other',
    name: 'Other',
    categories: strays.map((title) => ({
      id: title.toLowerCase().replace(/[^a-z0-9]+/g, '-'),
      name: title,
      title,
      groupId: 'other',
      groupName: 'Other',
      blocks: byTitle.get(title) ?? [],
    })),
  });
}

export const tree: TreeGroup[] = grouped
  .map((group) => {
    const categories = group.categories.filter((category) => category.blocks.length > 0);
    return { ...group, categories, count: categories.reduce((n, c) => n + c.blocks.length, 0) };
  })
  .filter((group) => group.categories.length > 0);

export const categoryById = new Map<string, TreeCategory>(
  tree.flatMap((group) => group.categories.map((category) => [category.id, category] as const)),
);

export const categoryOfBlock = new Map<string, TreeCategory>(
  tree.flatMap((group) =>
    group.categories.flatMap((category) => category.blocks.map((block) => [block.slug, category] as const)),
  ),
);

/** Blocks whose name or description holds the query; name matches first. */
export function searchBlocks(query: string): Block[] {
  const q = query.trim().toLowerCase();
  if (!q) return [];
  const byName: Block[] = [];
  const bySpec: Block[] = [];
  for (const block of blocks) {
    if (block.name.toLowerCase().includes(q)) byName.push(block);
    else if (block.spec.toLowerCase().includes(q)) bySpec.push(block);
  }
  return [...byName, ...bySpec];
}

export const plural = (n: number, word = 'block') => `${n} ${n === 1 ? word : `${word}s`}`;
