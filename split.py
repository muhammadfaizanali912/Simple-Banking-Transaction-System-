import os

source_file = r"c:\Users\M Faizan Ali\Documents\Faizan doc\Projects\Coal\Banking_Transaction_System.html"
target_dir = r"c:\Users\M Faizan Ali\Documents\Faizan doc\Projects\Coal\Banking_Web_App"

with open(source_file, 'r', encoding='utf-8') as f:
    content = f.read()

# Extract CSS
style_start = content.find('<style>')
style_end = content.find('</style>')
css_content = content[style_start + 7:style_end].strip()

# Extract JS
script_start = content.find('<script>')
script_end = content.find('</script>')
js_content = content[script_start + 8:script_end].strip()

# Extract HTML (replace style and script with external links)
html_content = content[:style_start] + '<link rel="stylesheet" href="style.css">\n' + content[style_end + 8:script_start] + '<script src="script.js"></script>\n' + content[script_end + 9:]

with open(os.path.join(target_dir, 'style.css'), 'w', encoding='utf-8') as f:
    f.write(css_content)

with open(os.path.join(target_dir, 'script.js'), 'w', encoding='utf-8') as f:
    f.write(js_content)

with open(os.path.join(target_dir, 'index.html'), 'w', encoding='utf-8') as f:
    f.write(html_content)

print("Successfully split the file into HTML, CSS, and JS.")
