#!/usr/bin/env python3
"""Host smoke test of the backported function bodies, not an ARM64 boot test."""
from pathlib import Path
import subprocess
import sys
import tempfile


def extract(text, start, stop):
    pos = text.index(start)
    return text[pos:text.index(stop, pos)]


def harness(root):
    main = (root/'init/main.c').read_text()
    task = (root/'include/linux/sched/task.h').read_text()
    init = (root/'init/init_task.c').read_text()
    # Stub only the host environment and decimal conversion; not a memparse unit test.
    return r'''
#include <assert.h>
#include <errno.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#define __init
#define CONFIG_GKI_TASK_STRUCT_VENDOR_SIZE_MAX 1024
#define memparse(p,end) strtoull(p,end,10)
typedef uint64_t u64;
struct task_struct { unsigned char body[4800]; } init_task;
int arch_task_struct_size;
''' + extract(init, 'u64 vendor_data_pad[', 'EXPORT_SYMBOL_GPL(vendor_data_pad)') + \
        extract(main, 'static void __init setup_arch_task_struct_size(', 'early_param(') + \
        extract(task, 'static inline void *android_task_vendor_data(', '#else') + r'''
int main(void) {
    struct { struct task_struct t; unsigned char tail[1024], guard[8]; } obj;
    _Static_assert(sizeof vendor_data_pad == 1024, "init_task capacity");
    setup_arch_task_struct_size();
    assert(arch_task_struct_size == sizeof obj.t);
    assert(task_struct_vendor_size_setup(NULL) == -EINVAL);
    assert(android_task_vendor_data(&init_task) == (void *)vendor_data_pad);
    assert(android_task_vendor_data(&obj.t) == (void *)obj.tail);
    char *values[] = {"0", "1", "512", "1024"};
    for (unsigned i = 0; i < 4; ++i) {
        int n = atoi(values[i]);
        assert(task_struct_vendor_size_setup(values[i]) == 0);
        assert(arch_task_struct_size == sizeof(obj.t) + n);
        memset(&obj, 0xa5, sizeof(obj));
        memset(vendor_data_pad, 0xa5, sizeof vendor_data_pad);
        android_init_dynamic_vendor_data(&obj.t);
        android_init_dynamic_vendor_data(&init_task);
        for (int j = 0; j < 1024; ++j) {
            int expected = j < n ? 0 : 0xa5;
            assert(obj.tail[j] == expected);
            assert(((unsigned char *)vendor_data_pad)[j] == expected);
        }
        assert(obj.t.body[4799] == 0xa5 && obj.guard[0] == 0xa5);
        assert(task_struct_vendor_size_setup("1025") == -EINVAL);
        assert(arch_task_struct_size == sizeof(obj.t) + n);
    }
    return 0;
}
'''


if __name__ == '__main__':
    source = harness(Path(sys.argv[1]))
    with tempfile.TemporaryDirectory() as directory:
        exe = Path(directory)/'task-test'
        subprocess.run(['cc', '-std=c11', '-x', 'c', '-', '-o', exe], input=source, text=True, check=True)
        subprocess.run([exe], check=True, timeout=10)
    print('Host harness: initial/ordinary tasks, default, NULL, 0/1/512/1024/1025 and guards passed.')
