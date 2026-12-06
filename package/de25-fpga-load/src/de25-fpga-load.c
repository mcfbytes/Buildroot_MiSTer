// SPDX-License-Identifier: GPL-2.0-only
/* de25-fpga-load - load a full FPGA image by firmware name through fpga-mgr. */
#include <linux/array_size.h>
#include <linux/atomic.h>
#include <linux/fpga/fpga-mgr.h>
#include <linux/miscdevice.h>
#include <linux/mm.h>
#include <linux/module.h>
#include <linux/of.h>
#include <linux/pfn.h>
#include <linux/random.h>
#include <linux/sched/mm.h>
#include <linux/sched/signal.h>
#include <linux/sched/task.h>
#include <linux/slab.h>
#include <linux/string.h>
#include <linux/time64.h>
#include <linux/timekeeping.h>

/* stratix10-soc waits this long for the SDM to report completion; 0 fails at once. */
#define DE25_FPGA_COMPLETE_TIMEOUT_US	(30 * USEC_PER_SEC)

/* The board DTS carries both; the stock driver binds the generic one. */
static const char * const de25_fpga_mgr_compat[] = {
	"intel,agilex5-soc-fpga-mgr",
	"intel,agilex-soc-fpga-mgr",
};

/* The fabric windows (board DTS: lw-bridge, h2f-bridge). An access to one during a load never */
/* completes and wedges its CPU (docs/de25-fpga-reconfig.md §7.5), so a load waits for none. */
static const struct { phys_addr_t base, size; } de25_fabric_windows[] = {
	{ 0x20000000, 0x00200000 },
	{ 0x40000000, 0x40000000 },
};
#define DE25_SCAN_MAX	1024

/* A PFN mapping (UIO window or /dev/mem) is contiguous: its first page dates the whole range. */
static bool de25_vma_maps_fabric(struct vm_area_struct *vma)
{
	struct follow_pfnmap_args args = { .vma = vma, .address = vma->vm_start };
	unsigned long first, last;
	unsigned int i;

	if (!(vma->vm_flags & VM_PFNMAP) || follow_pfnmap_start(&args))
		return false;
	first = args.pfn;
	follow_pfnmap_end(&args);
	last = first + vma_pages(vma) - 1;
	for (i = 0; i < ARRAY_SIZE(de25_fabric_windows); i++)
		if (first <= PHYS_PFN(de25_fabric_windows[i].base + de25_fabric_windows[i].size - 1) &&
		    last >= PHYS_PFN(de25_fabric_windows[i].base))
			return true;
	return false;
}

/* The pid of a process other than the caller with a fabric window mapped, else 0. */
static pid_t de25_fabric_user(struct device *dev, char comm[TASK_COMM_LEN])
{
	struct task_struct **tasks, *p;
	unsigned int n = 0, i;
	pid_t pid = 0;

	tasks = kmalloc_array(DE25_SCAN_MAX, sizeof(*tasks), GFP_KERNEL);
	if (!tasks)
		return 0;
	rcu_read_lock();
	for_each_process(p) {
		if (p->flags & PF_KTHREAD)
			continue;
		if (n == DE25_SCAN_MAX) {
			dev_warn(dev, "more than %d processes: the fabric-user check is partial\n", DE25_SCAN_MAX);
			break;
		}
		get_task_struct(p);
		tasks[n++] = p;
	}
	rcu_read_unlock();

	for (i = 0; i < n; i++) {
		struct mm_struct *mm = pid ? NULL : get_task_mm(tasks[i]);
		struct vm_area_struct *vma;

		if (mm && mm != current->mm) {
			mmap_read_lock(mm);
			for (vma = find_vma(mm, 0); vma; vma = find_vma(mm, vma->vm_end))
				if (de25_vma_maps_fabric(vma)) {
					pid = task_pid_nr(tasks[i]);
					strscpy_pad(comm, tasks[i]->comm, TASK_COMM_LEN);
					break;
				}
			mmap_read_unlock(mm);
		}
		if (mm)
			mmput(mm);
		put_task_struct(tasks[i]);
	}
	kfree(tasks);
	return pid;
}

/* generation moves before a load reaches the fabric, completed after it returns. */
/* The nonce tells module loads apart. Equal counts: no load in flight, state is final. */
static u64 de25_fpga_load_nonce;
static atomic64_t de25_fpga_load_count = ATOMIC64_INIT(0);
static atomic64_t de25_fpga_load_done = ATOMIC64_INIT(0);

static ssize_t load_store(struct device *dev, struct device_attribute *attr,
			  const char *buf, size_t count)
{
	struct fpga_image_info *info;
	struct fpga_manager *mgr;
	struct device_node *np;
	char *copy, *name, comm[TASK_COMM_LEN];
	ktime_t start;
	pid_t pid;
	unsigned int i;
	int ret;

	copy = kstrndup(buf, count, GFP_KERNEL);
	if (!copy)
		return -ENOMEM;
	name = strim(copy);
	if (!*name || strchr(name, '/')) {
		ret = -EINVAL;
		goto out_copy;
	}

	np = NULL;
	for (i = 0; !np && i < ARRAY_SIZE(de25_fpga_mgr_compat); i++)
		np = of_find_compatible_node(NULL, NULL, de25_fpga_mgr_compat[i]);
	if (!np) {
		dev_err(dev, "no FPGA manager node in the device tree\n");
		ret = -ENODEV;
		goto out_copy;
	}
	mgr = of_fpga_mgr_get(np);
	of_node_put(np);
	if (IS_ERR(mgr)) {
		ret = PTR_ERR(mgr);
		goto out_copy;
	}

	info = fpga_image_info_alloc(dev);
	if (!info) {
		ret = -ENOMEM;
		goto out_mgr;
	}
	info->firmware_name = devm_kstrdup(dev, name, GFP_KERNEL);
	if (!info->firmware_name) {
		ret = -ENOMEM;
		goto out_info;
	}
	/* Full reconfiguration: no FPGA_MGR_PARTIAL_RECONFIG in info->flags. */
	info->config_complete_timeout_us = DE25_FPGA_COMPLETE_TIMEOUT_US;

	ret = fpga_mgr_lock(mgr);
	if (ret) {
		dev_warn(dev, "%s: a load is already in progress\n", name);
		goto out_info;
	}
	pid = de25_fabric_user(dev, comm);
	if (pid) {
		dev_warn(dev, "%s: refused: pid %d (%s) has a fabric window mapped\n", name, pid, comm);
		fpga_mgr_unlock(mgr);
		ret = -EBUSY;
		goto out_info;
	}
	atomic64_inc(&de25_fpga_load_count);
	start = ktime_get();
	ret = fpga_mgr_load(mgr, info);
	atomic64_inc(&de25_fpga_load_done);
	fpga_mgr_unlock(mgr);
	if (ret)
		dev_err(dev, "%s: load failed (%d)\n", name, ret);
	else
		dev_info(dev, "%s: loaded in %lld ms\n", name,
			 ktime_ms_delta(ktime_get(), start));

out_info:
	fpga_image_info_free(info);
out_mgr:
	fpga_mgr_put(mgr);
out_copy:
	kfree(copy);
	return ret ? ret : count;
}
static DEVICE_ATTR_WO(load);

static ssize_t generation_show(struct device *dev, struct device_attribute *attr, char *buf)
{
	return sysfs_emit(buf, "%016llx-%llu\n", de25_fpga_load_nonce,
			  (unsigned long long)atomic64_read(&de25_fpga_load_count));
}
static DEVICE_ATTR_RO(generation);

static ssize_t completed_show(struct device *dev, struct device_attribute *attr, char *buf)
{
	return sysfs_emit(buf, "%016llx-%llu\n", de25_fpga_load_nonce,
			  (unsigned long long)atomic64_read(&de25_fpga_load_done));
}
static DEVICE_ATTR_RO(completed);

static struct attribute *de25_fpga_load_attrs[] = {
	&dev_attr_load.attr,
	&dev_attr_generation.attr,
	&dev_attr_completed.attr,
	NULL
};
ATTRIBUTE_GROUPS(de25_fpga_load);

/* The node only carries the sysfs attribute; opening it does nothing. */
static const struct file_operations de25_fpga_load_fops = {
	.owner = THIS_MODULE,
};

static struct miscdevice de25_fpga_load_misc = {
	.minor = MISC_DYNAMIC_MINOR,
	.name = "de25-fpga-load",
	.fops = &de25_fpga_load_fops,
	.groups = de25_fpga_load_groups,
};

static int __init de25_fpga_load_init(void)
{
	de25_fpga_load_nonce = get_random_u64();
	return misc_register(&de25_fpga_load_misc);
}

/* No module_exit: it cannot be unloaded, so one nonce and one count span the whole boot. */
module_init(de25_fpga_load_init);

MODULE_DESCRIPTION("DE25-Nano full-bitstream load trigger");
MODULE_LICENSE("GPL");
