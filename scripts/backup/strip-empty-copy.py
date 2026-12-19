# Removes COPY blocks that carry no rows from a pg_dump data file (they restore nothing,
# and some target internal Storage tables the postgres role may not write).
import sys
src, dst = sys.argv[1], sys.argv[2]
out, buf, in_copy, removed = [], [], False, 0
for line in open(src, encoding="utf-8"):
    if not in_copy and line.startswith("COPY "):
        in_copy, buf = True, [line]
        continue
    if in_copy:
        buf.append(line)
        if line.rstrip("\n") == "\\.":
            in_copy = False
            if len(buf) == 2:
                removed += 1
            else:
                out.extend(buf)
        continue
    out.append(line)
open(dst, "w", encoding="utf-8").writelines(out)
print(f"removed {removed} empty COPY blocks")
