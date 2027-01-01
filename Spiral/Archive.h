#include <stdint.h>
#include <stddef.h>
struct archive;
struct archive_entry;
struct archive *archive_read_new(void);
int archive_read_support_filter_all(struct archive *);
int archive_read_support_format_all(struct archive *);
int archive_read_open_filename(struct archive *,const char *,size_t);
int archive_read_next_header(struct archive *,struct archive_entry **);
const char *archive_entry_pathname(struct archive_entry *);
uint16_t archive_entry_filetype(struct archive_entry *);
const char *archive_entry_symlink(struct archive_entry *);
const char *archive_entry_hardlink(struct archive_entry *);
int64_t archive_entry_size(struct archive_entry *);
long archive_read_data(struct archive *,void *,size_t);
int archive_read_free(struct archive *);

// cdrtools 3.02a09, libedc/ecc.h. Address in frames, including the 150-frame lead-in offset.
int do_encode_L2(unsigned char *inout, int sectortype, unsigned address);
enum { SPIRAL_XA_FORM1 = 3 };
