import { useLocalSearchParams } from 'expo-router';

import { CategoryScreen } from '@/gallery/category-screen';
import { tree } from '@/gallery/tree';

export function generateStaticParams() {
  return tree.flatMap((group) => group.categories.map((category) => ({ id: category.id })));
}

export default function CategoryRoute() {
  const { id } = useLocalSearchParams<{ id: string }>();
  return <CategoryScreen id={id} />;
}
