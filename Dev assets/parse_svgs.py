import xml.etree.ElementTree as ET
import os

folder = "/Users/elijahkolawole/code/Kaiwe/Dev assets/screenshots"
for filename in sorted(os.listdir(folder)):
    if filename.endswith(".svg"):
        filepath = os.path.join(folder, filename)
        try:
            tree = ET.parse(filepath)
            root = tree.getroot()
            texts = []
            for elem in root.iter():
                # check tag ignoring namespace
                tag_name = elem.tag.split('}')[-1].lower()
                if 'text' in tag_name:
                    # extract all text
                    t = "".join(elem.itertext()).strip()
                    if t:
                        texts.append(t)
            
            print(f"=== {filename} ({len(texts)} texts) ===")
            unique_texts = []
            for t in texts:
                if t not in unique_texts:
                    unique_texts.append(t)
            print(", ".join(unique_texts[:35]))
            print("-" * 40)
        except Exception as e:
            print(f"Error parsing {filename}: {e}")
