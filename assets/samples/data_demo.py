# pandas and matplotlib are compiled for Android and bundled in the app.
import pandas as pd

df = pd.DataFrame({
    'lang': ['Python', 'Dart', 'Kotlin', 'Swift'],
    'stars': [48, 12, 9, 7],
})
print(df.to_string(index=False))
print()
print('total stars:', int(df['stars'].sum()))
print('best:', df.loc[df['stars'].idxmax(), 'lang'])
