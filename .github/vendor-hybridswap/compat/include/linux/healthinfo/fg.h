/* SPDX-License-Identifier: GPL-2.0-only */
/*
 * Minimal compatibility header for the public OnePlus fg.h ABI.
 * The full vendor header also includes fs/proc/oplus_healthinfo/fg_uid/fg_uid.h;
 * only is_fg() is needed by hybridswap_zram when CONFIG_FG_TASK_UID is set.
 */
#ifndef _LINUX_HEALTHINFO_FG_H
#define _LINUX_HEALTHINFO_FG_H

#include <linux/cred.h>
#include <linux/sched.h>
#include <linux/types.h>

extern bool is_fg(int uid);

#ifdef CONFIG_FG_TASK_UID
static inline int current_is_fg(void)
{
	return is_fg(current_uid().val) ? 1 : 0;
}

static inline int task_is_fg(struct task_struct *tsk)
{
	return is_fg(task_uid(tsk).val) ? 1 : 0;
}
#else
static inline int current_is_fg(void)
{
	return 0;
}

static inline int task_is_fg(struct task_struct *tsk)
{
	return 0;
}
#endif

#endif
