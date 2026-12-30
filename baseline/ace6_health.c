// SPDX-License-Identifier: GPL-2.0
/* Read-only aggregate counters. No command parser, task names or addresses. */
#include <crypto/sha2.h>
#include <linux/capability.h>
#include <linux/file.h>
#include <linux/fs.h>
#include <linux/init.h>
#include <linux/kernel_stat.h>
#include <linux/mm.h>
#include <linux/proc_fs.h>
#include <linux/sched/stat.h>
#include <linux/seq_file.h>
#include <linux/sizes.h>
#include <linux/slab.h>
#include <linux/vmstat.h>
#include "ace6_pin.h"

static bool ace6_reader_ok(void)
{
	struct file *exe;
	loff_t pos = 0, size;
	u8 digest[SHA256_DIGEST_SIZE], *buf;
	bool ok = false;

	if (!capable(CAP_SYS_ADMIN))
		return false;
	exe = get_task_exe_file(current);
	if (!exe)
		return false;
	size = i_size_read(file_inode(exe));
	if (size < 64 || size > SZ_64K)
		goto out;
	buf = kmalloc(size, GFP_KERNEL);
	if (!buf)
		goto out;
	if (kernel_read(exe, buf, size, &pos) == size) {
		sha256(buf, size, digest);
		ok = !memcmp(digest, ace6_pin, sizeof(digest));
	}
	kfree(buf);
out:
	fput(exe);
	return ok;
}

static int ace6_health_show(struct seq_file *m, void *unused)
{
	unsigned long events[NR_VM_EVENT_ITEMS];

	if (!ace6_reader_ok())
		return -EACCES;
	all_vm_events(events);
	seq_puts(m, "BRIDGE_ABI=1\n");
	seq_printf(m, "READER_SHA=%*phN\n", 32, ace6_pin);
	seq_printf(m, "RUNNABLE=%u\nSWITCHES=%llu\n", nr_running(), nr_context_switches());
	seq_printf(m, "SWAP_IN=%lu\nSWAP_OUT=%lu\n", events[PSWPIN], events[PSWPOUT]);
	seq_printf(m, "MAJOR_FAULTS=%lu\nOOM_EVENTS=%lu\n", events[PGMAJFAULT], events[OOM_KILL]);
	seq_printf(m, "RECLAIMED=%lu\n", events[PGSTEAL_KSWAPD] + events[PGSTEAL_DIRECT]);
	seq_puts(m, "BRIDGE_END=1\n");
	return 0;
}

static int __init ace6_health_init(void)
{
	return proc_create_single("ace6_health", 0400, NULL, ace6_health_show) ? 0 : -ENOMEM;
}
late_initcall(ace6_health_init);
