import numpy as np
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

timestamps = np.fromfile("miss_times_ns.txt", sep="\n")
inter_miss_ns = np.diff(timestamps)

print(f"Total cache misses: {len(timestamps):,}")
print(f"Min interval:       {inter_miss_ns.min():.2f} ns")
print(f"Median interval:    {np.median(inter_miss_ns):.2f} ns")
print(f"Mean interval:      {inter_miss_ns.mean():.2f} ns")
print(f"99th percentile:    {np.percentile(inter_miss_ns, 99):.2f} ns")
print(f"Max interval:       {inter_miss_ns.max():.2f} ns")

# Clip extreme OS/pk syscall gaps above the 99th percentile for a clean distribution, although with so many misses, it wouldn't matter
p99 = np.percentile(inter_miss_ns, 99)
clipped = inter_miss_ns[inter_miss_ns <= p99]

plt.figure(figsize=(10, 5))
plt.hist(clipped, bins=60, color="#2b6cb0", edgecolor="black", alpha=0.85)
plt.title("Inter-Cache-Miss Time Histogram — ptr_chase (1 GHz Spike + SystemC)")
plt.xlabel("Inter-Cache-Miss Time (ns)")
plt.ylabel("Frequency (Cache Misses)")
plt.grid(axis="y", linestyle="--", alpha=0.5)
plt.tight_layout()
plt.savefig("inter_miss_histogram.png", dpi=150)
print("Saved inter_miss_histogram.png")
