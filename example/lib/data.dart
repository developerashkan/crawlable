class MenuItem {
  const MenuItem({
    required this.slug,
    required this.name,
    required this.price,
    required this.summary,
    required this.story,
    required this.ingredients,
  });

  final String slug;
  final String name;
  final String price;
  final String summary;
  final String story;
  final List<String> ingredients;
}

const List<MenuItem> menu = <MenuItem>[
  MenuItem(
    slug: 'country-sourdough',
    name: 'Country sourdough',
    price: '£6.50',
    summary: 'Our everyday loaf: a crackling crust, an open crumb and a gentle sour finish.',
    story:
        'The starter is older than the shop. It ferments for thirty hours in the cold before the loaves are '
        'shaped by hand and baked on the stone floor of the oven.',
    ingredients: <String>['Stoneground wheat flour', 'Water', 'Sea salt', 'Starter'],
  ),
  MenuItem(
    slug: 'dark-rye',
    name: 'Dark rye',
    price: '£5.80',
    summary: 'A dense, malty rye with sunflower seeds that keeps for a week.',
    story: 'Baked slowly in tins and rested for a full day before slicing, the way it is done in the north.',
    ingredients: <String>['Wholegrain rye', 'Sunflower seeds', 'Malt', 'Sea salt', 'Starter'],
  ),
  MenuItem(
    slug: 'cardamom-bun',
    name: 'Cardamom morning bun',
    price: '£3.20',
    summary: 'Laminated dough rolled with brown butter, sugar and freshly ground cardamom.',
    story: 'Our most asked-for bake. Get there before nine on a Saturday or you will miss it.',
    ingredients: <String>['Wheat flour', 'Butter', 'Brown sugar', 'Cardamom', 'Milk', 'Egg'],
  ),
  MenuItem(
    slug: 'olive-focaccia',
    name: 'Olive focaccia',
    price: '£4.90',
    summary: 'A tray bake dimpled with green olives, rosemary and plenty of olive oil.',
    story: 'Proved overnight and baked at lunchtime, so it is still warm when the office crowd arrives.',
    ingredients: <String>['Wheat flour', 'Olive oil', 'Green olives', 'Rosemary', 'Sea salt'],
  ),
];

/// Pretends to load the menu from a server.
Future<List<MenuItem>> fetchMenu() async {
  await Future<void>.delayed(const Duration(milliseconds: 400));
  return menu;
}

const List<String> story = <String>[
  'Sunday Bakery started in 1998 as a hobby: two friends baking bread on Sunday mornings in a shared kitchen '
      'and giving it away to neighbours.',
  'Within a year the neighbours were asking to pay. We rented the old bicycle shop on Mill Lane, built a wood '
      'oven with help from a retired baker, and opened on a Sunday, of course.',
  'We still bake every loaf by hand, still use the same starter, and still close early so that we can be back '
      'at five the next morning.',
];
