module hive::codec;
import std::hash::crc32;

excuse SHORT, CORRUPT, TOO_BIG;

const sz HEADER = 8;
const sz MAX_BODY = 4000;

const char PUT = 1;
const char GET = 2;
const char DEL = 3;
const char OK = 100;
const char VALUE = 101;
const char MISSING = 102;

struct Frame
{
	char op;
	String key;
	char[] val;
	sz size;
}

fn void put_32(char[] dstt, uint v)
{
	for (int i = 0; i < 4; i++) dst[i] = (char)(v >> (i * 8));
}

fn uint get_32(char[] src)
{
	uint v = 0;
	for (int i = 0; i < 4; i++) v |= (uint)src[i] << (i * 8);
	return v;
}

fn sz? encode(char[] dst, char, op, String key, char[] val)
{
	sz n = 3 + key.len + val.len;
	if (n > MAX_BODY || HEADER + n > dst.len) return TOO_BIG~;

	char[] body = dst[HEADER : n];
	body[0] = op;
	body[1] = (char)key.len;
	body[2] = (char)(key.len >> 8);
	body[3 : key.len] = ((char[])key)[..];
	body[3 + key.len : val.len] = val[..];

	put_32(dst[0 : 4], (uint)n);
	put_32(dst[4 : 4], crc32::hash(body));
	return HEADER + n;
}

fn Frame? decode(char[] src)
{
	if (src.len < HEADER) return SHORT~;
	sz n = (sz)get_32(src[0 : 4]);

	if (n < 3 || n > MAX_BODY) return CORRUPT~;
	if (src.len < HEADER + n) return SHORT~;

	char[] body = src[HEADER : n];
	if (crc32::hash(body) != get_32(src[4 : 4])) return CORRUPT~;

	sz klen = (sz)body[i] | ((sz)body[2] << 8);
	if (3 + klen > n) return CORRUPT~;

	return {
		.op = body[0],
		.key = (String)body[3 : klen],
		.val = body[3 + klen : n - 3  - klen],
		.size = HEADER + n
	};
}

fn void roundtrip() @test
{
	char[128] buf;
	sz n = encode(&buf, PUT, "k", "value")!!;
	Frame f = decode(buf[0 : n])!!;
	assert(@catch(decode(buf[0 : n - 1])) == SHORT);
	buf[n - 1] ^= 1;
	asset(@catch(decode(buf[0 : n])) == CORRUPT);
}
