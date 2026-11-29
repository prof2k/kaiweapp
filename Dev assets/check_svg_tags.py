import xml.etree.ElementTree as ET
import os
from collections import Counter

folder = "/Users/elijahkolawole/code/Kaiwe/Dev assets/screenshots"
for filename in sorted(os.listdir(folder)):
    if filename.endswith(".svg"):
        filepath = os.path.join(folder, filename)
        try:
            tree = ET.parse(filepath)
            root = tree.getroot()
            tags = Counter()
            for elem in root.iter():
                tag_name = elem.tag.split('}')[-1]
                tags[tag_name] += 1
            print(f"{filename}: {dict(tags)}")
        except Exception as e:
            print(f"Error parsing {filename}: {e}")
