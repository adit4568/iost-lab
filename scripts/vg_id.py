import re, sys
s = open(sys.argv[1], errors='ignore').read()
m = re.search(r'"returns":\s*\[\s*"\[\\"(\d+)\\"\]', s)
print(m.group(1) if m else "ERR")
