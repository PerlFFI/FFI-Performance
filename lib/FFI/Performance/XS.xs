#include <foo.h>
#include "EXTERN.h"
#include "perl.h"
#include "XSUB.h"

/* Records are passed to and from Perl as hash references with keys x and y. */

static void
xs_hv_to_point(pTHX_ SV *ref, test_point_t *p)
{
  HV *hv;
  SV **sv;
  if(!SvROK(ref) || SvTYPE(SvRV(ref)) != SVt_PVHV)
    croak("expected a hash reference");
  hv = (HV*) SvRV(ref);
  sv = hv_fetchs(hv, "x", 0);
  p->x = sv ? (int32_t) SvIV(*sv) : 0;
  sv = hv_fetchs(hv, "y", 0);
  p->y = sv ? (int32_t) SvIV(*sv) : 0;
}

/*
 * Callbacks: a hand-written binding typically keeps the Perl code reference
 * in a static and passes a C trampoline that calls it.  Not reentrant or
 * thread safe, which is fine for this benchmark.
 */

static SV *xs_callback_sv = NULL;

static int
xs_callback_trampoline(int value)
{
  dTHX;
  dSP;
  int count;
  int ret;
  ENTER;
  SAVETMPS;
  PUSHMARK(SP);
  mXPUSHi(value);
  PUTBACK;
  count = call_sv(xs_callback_sv, G_SCALAR);
  SPAGAIN;
  ret = count == 1 ? (int) POPi : 0;
  PUTBACK;
  FREETMPS;
  LEAVE;
  return ret;
}

/*
 * Handles (cases 28-36): the same representation and checks as the stock
 * T_PTROBJ typemap, and as FFI::Platypus's object(Class): a reference to
 * the address as an integer, blessed into the handle class.  An argument
 * must be an object of that class (or a subclass); anything else croaks.
 * The _opaque functions pass the address as a plain integer instead.
 */

#define XS_HANDLE_CLASS "FFI::Performance::XS::Handle"

static test_handle_t *
xs_sv_to_handle(pTHX_ SV *sv)
{
  if(sv_isobject(sv) && sv_derived_from(sv, XS_HANDLE_CLASS))
  {
    SV *inner = SvRV(sv);
    return SvOK(inner) ? INT2PTR(test_handle_t *, SvIV(inner)) : NULL;
  }
  croak("argument must be an object of class %s", XS_HANDLE_CLASS);
  return NULL; /* not reached */
}

static SV *
xs_handle_to_sv(pTHX_ test_handle_t *h)
{
  if(h == NULL)
    return &PL_sv_undef;
  return sv_setref_pv(newSV(0), XS_HANDLE_CLASS, (void *) h);
}

static int32_t
xs_handle_mixed(pTHX_ test_handle_t *h, const char *name, IV n, SV *out)
{
  int32_t value, ret;
  SV *target = NULL;
  if(SvROK(out))
  {
    target = SvRV(out);
    value = (int32_t) SvIV(target);
  }
  ret = test_handle_mixed(h, name, (int32_t) n, target ? &value : NULL);
  if(target != NULL && !SvREADONLY(target))
    sv_setiv(target, value);
  return ret;
}

/*
 * Arrays (cases 37-55): as a hand-written binding usually does it, each
 * array is copied into a buffer allocated with Newx for the call, its
 * elements read with av_fetch; only test_array_flip_sint32, whose native
 * function writes to the array, copies the elements back.
 */

static AV *
xs_av(pTHX_ SV *ref, const char *what)
{
  if(!SvROK(ref) || SvTYPE(SvRV(ref)) != SVt_PVAV)
    croak("%s: expected an array reference", what);
  return (AV *) SvRV(ref);
}

static SV *
xs_av_elem(pTHX_ AV *av, SSize_t i)
{
  SV **sv = av_fetch(av, i, 0);
  return sv ? *sv : &PL_sv_undef;
}

/* the array's length, which must cover the n elements the function reads */
static SSize_t
xs_av_count(pTHX_ AV *av, UV n, const char *what)
{
  SSize_t count = av_len(av) + 1;
  if((UV) count < n)
    croak("%s: %" UVuf " elements requested but the array has %" IVdf, what, n, (IV) count);
  return count;
}

#define XS_ARRAY_CHECKSUM(func, ctype, conv)                          \
  {                                                                   \
    AV *av = xs_av(aTHX_ array, #func);                               \
    SSize_t count = xs_av_count(aTHX_ av, n, #func);                  \
    SSize_t i;                                                        \
    ctype *buffer;                                                    \
    Newx(buffer, count ? count : 1, ctype);                           \
    for(i = 0; i < count; i++)                                        \
    {                                                                 \
      SV *e = xs_av_elem(aTHX_ av, i);                                \
      buffer[i] = (ctype) conv(e);                                    \
    }                                                                 \
    RETVAL = func(buffer, (size_t) n);                                \
    Safefree(buffer);                                                 \
  }

static const char *
xs_string_or_null(pTHX_ SV *sv)
{
  return SvOK(sv) ? SvPV_nolen(sv) : NULL;
}

MODULE = FFI::Performance::XS   PACKAGE = FFI::Performance::XS

int
test1(input)
    int input


const char *
test2(input)
    const char *input


int
test3(i1,i2,i3,i4,i5,i6,i7,i8,i9,i10)
    int i1
    int i2
    int i3
    int i4
    int i5
    int i6
    int i7
    int i8
    int i9
    int i10


int
test1_oo(self, input)
    SV* self
    int input
  CODE:
    RETVAL = test1(input);
  OUTPUT:
    RETVAL


const char *
test2_oo(self, input)
    SV *self
    const char *input
  CODE:
    RETVAL = test2(input);
  OUTPUT:
    RETVAL


int
test3_oo(self, i1,i2,i3,i4,i5,i6,i7,i8,i9,i10)
    SV *self
    int i1
    int i2
    int i3
    int i4
    int i5
    int i6
    int i7
    int i8
    int i9
    int i10
  CODE:
    RETVAL = test3(i1,i2,i3,i4,i5,i6,i7,i8,i9,i10);
  OUTPUT:
    RETVAL


int
test4(i1,i2)
    SV* i1
    SV* i2
  PREINIT:
    int int1, int2;
    int *ptr1, *ptr2;
    SV *sv1, *sv2;
  CODE:
    /* 
     * XS version has an advantage over Platypus
     * in that it can save the SV
     */
    if(SvROK(i1))
    {
      sv1 = SvRV(i1);
      int1 = SvIV(sv1);
      ptr1 = &int1;
    }
    else
      ptr1 = NULL;
    if(SvROK(i2))
    {
      sv2 = SvRV(i2);
      int2 = SvIV(sv2);
      ptr2 = &int2;
    }
    else
      ptr2 = NULL;
    RETVAL = test4(ptr1, ptr2);
    if(ptr1 != NULL && !SvREADONLY(sv1))
        sv_setiv(sv1, *ptr1);
    if(ptr2 != NULL && !SvREADONLY(sv2))
        sv_setiv(sv2, *ptr2);
  OUTPUT:
    RETVAL

int
test4_oo(self,i1,i2)
    SV* self
    SV* i1
    SV* i2
  PREINIT:
    int int1, int2;
    int *ptr1, *ptr2;
    SV *sv1, *sv2;
  CODE:
    if(SvROK(i1))
    {
      sv1 = SvRV(i1);
      int1 = SvIV(sv1);
      ptr1 = &int1;
    }
    else
      ptr1 = NULL;
    if(SvROK(i2))
    {
      sv2 = SvRV(i2);
      int2 = SvIV(sv2);
      ptr2 = &int2;
    }
    else
      ptr2 = NULL;
    RETVAL = test4(ptr1, ptr2);
    if(ptr1 != NULL && !SvREADONLY(sv1))
        sv_setiv(sv1, *ptr1);
    if(ptr2 != NULL && !SvREADONLY(sv2))
        sv_setiv(sv2, *ptr2);
  OUTPUT:
    RETVAL


int
test5(length, array)
    int length
    SV *array
  PREINIT:
    int i,ret;
    AV *av;
    int *intarray;
    int count;
    SV *tmp;
  CODE:
    if(SvROK(array) && SvTYPE(SvRV(array)) == SVt_PVAV)
    {
      av = (AV*) SvRV(array);
      count = av_len(av)+1;
      Newx(intarray, count, int);
      for(i=0,ret=0; i<count; i++)
      {
        intarray[i] = SvIV(*av_fetch(av, i, 1));
      }
    }
    else
      intarray = NULL;
      
    RETVAL = test5(length, intarray);
    
    if(intarray != NULL)
    {
      for(i=0,ret=0; i<count; i++)
      {
        tmp = *av_fetch(av, i, 1);
        if(!SvREADONLY(tmp))
          sv_setiv(tmp, intarray[i]);
      }
      Safefree(intarray);
    }
  OUTPUT:
    RETVAL

int
test5_oo(self,length, array)
    SV *self
    int length
    SV *array
  PREINIT:
    int i,ret;
    AV *av;
    int *intarray;
    int count;
    SV *tmp;
  CODE:
    if(SvROK(array) && SvTYPE(SvRV(array)) == SVt_PVAV)
    {
      av = (AV*) SvRV(array);
      count = av_len(av)+1;
      Newx(intarray, count, int);
      for(i=0,ret=0; i<count; i++)
      {
        intarray[i] = SvIV(*av_fetch(av, i, 1));
      }
    }
    else
      intarray = NULL;
      
    RETVAL = test5(length, intarray);
    
    if(intarray != NULL)
    {
      for(i=0,ret=0; i<count; i++)
      {
        tmp = *av_fetch(av, i, 1);
        if(!SvREADONLY(tmp))
          sv_setiv(tmp, intarray[i]);
      }
      Safefree(intarray);
    }
  OUTPUT:
    RETVAL


int
test_zero()


void
test_void()


int
test_void_count()


IV
test_sint8(x)
    IV x
  CODE:
    RETVAL = test_sint8((int8_t) x);
  OUTPUT:
    RETVAL


UV
test_uint8(x)
    UV x
  CODE:
    RETVAL = test_uint8((uint8_t) x);
  OUTPUT:
    RETVAL


IV
test_sint16(x)
    IV x
  CODE:
    RETVAL = test_sint16((int16_t) x);
  OUTPUT:
    RETVAL


UV
test_uint16(x)
    UV x
  CODE:
    RETVAL = test_uint16((uint16_t) x);
  OUTPUT:
    RETVAL


IV
test_sint32(x)
    IV x
  CODE:
    RETVAL = test_sint32((int32_t) x);
  OUTPUT:
    RETVAL


UV
test_uint32(x)
    UV x
  CODE:
    RETVAL = test_uint32((uint32_t) x);
  OUTPUT:
    RETVAL


#if IVSIZE >= 8

IV
test_sint64(x)
    IV x
  CODE:
    RETVAL = test_sint64((int64_t) x);
  OUTPUT:
    RETVAL


UV
test_uint64(x)
    UV x
  CODE:
    RETVAL = test_uint64((uint64_t) x);
  OUTPUT:
    RETVAL

#endif


NV
test_float(x)
    NV x
  CODE:
    RETVAL = test_float((float) x);
  OUTPUT:
    RETVAL


NV
test_double(x)
    NV x


NV
test_double_pair(a, b)
    NV a
    NV b


#if IVSIZE >= 8

NV
test_mixed(a, b, c, d, e, f)
    IV a
    UV b
    IV c
    IV d
    NV e
    NV f
  CODE:
    RETVAL = test_mixed((int8_t) a, (uint16_t) b, (int32_t) c, (int64_t) d, (float) e, (double) f);
  OUTPUT:
    RETVAL

#endif


int
test_int6(a, b, c, d, e, f)
    int a
    int b
    int c
    int d
    int e
    int f


IV
test_opaque_new()
  CODE:
    RETVAL = PTR2IV(test_opaque_new());
  OUTPUT:
    RETVAL


IV
test_opaque(p)
    IV p
  CODE:
    RETVAL = PTR2IV(test_opaque(INT2PTR(void *, p)));
  OUTPUT:
    RETVAL


IV
test_point_ptr(ref)
    SV *ref
  PREINIT:
    test_point_t p;
  CODE:
    xs_hv_to_point(aTHX_ ref, &p);
    RETVAL = test_point_ptr(&p);
  OUTPUT:
    RETVAL


IV
test_point_val(ref)
    SV *ref
  PREINIT:
    test_point_t p;
  CODE:
    xs_hv_to_point(aTHX_ ref, &p);
    RETVAL = test_point_val(p);
  OUTPUT:
    RETVAL


SV *
test_point_ret(x, y)
    IV x
    IV y
  PREINIT:
    test_point_t p;
    HV *hv;
  CODE:
    p = test_point_ret((int32_t) x, (int32_t) y);
    hv = newHV();
    hv_stores(hv, "x", newSViv(p.x));
    hv_stores(hv, "y", newSViv(p.y));
    RETVAL = newRV_noinc((SV*) hv);
  OUTPUT:
    RETVAL


#if IVSIZE >= 8

IV
test_varargs(count, ...)
    int count
  CODE:
    /* a C variadic call needs its arity at compile time */
    if(items - 1 != count)
      croak("test_varargs: count is %d but %d values given", count, (int) items - 1);
    switch(count)
    {
      case 0: RETVAL = test_varargs(0); break;
      case 1: RETVAL = test_varargs(1, (int64_t) SvIV(ST(1))); break;
      case 2: RETVAL = test_varargs(2, (int64_t) SvIV(ST(1)), (int64_t) SvIV(ST(2))); break;
      case 3: RETVAL = test_varargs(3, (int64_t) SvIV(ST(1)), (int64_t) SvIV(ST(2)), (int64_t) SvIV(ST(3))); break;
      default: croak("test_varargs: at most 3 values are supported");
    }
  OUTPUT:
    RETVAL

#endif


int
test_callback(cb, x)
    SV *cb
    int x
  CODE:
    xs_callback_sv = cb;
    RETVAL = test_callback(xs_callback_trampoline, x);
  OUTPUT:
    RETVAL


UV
test_array_sint32(array, n)
    SV *array
    UV n
  CODE:
    XS_ARRAY_CHECKSUM(test_array_sint32, int32_t, SvIV)
  OUTPUT:
    RETVAL


UV
test_array_sint32_ptr(array, n)
    SV *array
    UV n
  CODE:
    XS_ARRAY_CHECKSUM(test_array_sint32, int32_t, SvIV)
  OUTPUT:
    RETVAL


UV
test_array_uint32(array, n)
    SV *array
    UV n
  CODE:
    XS_ARRAY_CHECKSUM(test_array_uint32, uint32_t, SvUV)
  OUTPUT:
    RETVAL


UV
test_array_uint8(array, n)
    SV *array
    UV n
  CODE:
    XS_ARRAY_CHECKSUM(test_array_uint8, uint8_t, SvUV)
  OUTPUT:
    RETVAL


#if IVSIZE >= 8

UV
test_array_sint64(array, n)
    SV *array
    UV n
  CODE:
    XS_ARRAY_CHECKSUM(test_array_sint64, int64_t, SvIV)
  OUTPUT:
    RETVAL

#endif


UV
test_array_double(array, n)
    SV *array
    UV n
  CODE:
    XS_ARRAY_CHECKSUM(test_array_double, double, SvNV)
  OUTPUT:
    RETVAL


UV
test_array_string(array, n)
    SV *array
    UV n
  CODE:
    {
      AV *av = xs_av(aTHX_ array, "test_array_string");
      SSize_t count = xs_av_count(aTHX_ av, n, "test_array_string");
      SSize_t i;
      const char **buffer;
      Newx(buffer, count ? count : 1, const char *);
      for(i = 0; i < count; i++)
        buffer[i] = xs_string_or_null(aTHX_ xs_av_elem(aTHX_ av, i));
      RETVAL = test_array_string(buffer, (size_t) n);
      Safefree(buffer);
    }
  OUTPUT:
    RETVAL


UV
test_array_flip_sint32(array, n)
    SV *array
    UV n
  CODE:
    {
      AV *av = xs_av(aTHX_ array, "test_array_flip_sint32");
      SSize_t count = xs_av_count(aTHX_ av, n, "test_array_flip_sint32");
      SSize_t i;
      int32_t *buffer;
      Newx(buffer, count ? count : 1, int32_t);
      for(i = 0; i < count; i++)
        buffer[i] = (int32_t) SvIV(xs_av_elem(aTHX_ av, i));
      RETVAL = test_array_flip_sint32(buffer, (size_t) n);
      for(i = 0; i < count; i++)
      {
        SV **e = av_fetch(av, i, 1);
        if(e != NULL && !SvREADONLY(*e))
          sv_setiv(*e, buffer[i]);
      }
      Safefree(buffer);
    }
  OUTPUT:
    RETVAL


UV
test_array_mixed(a, pair, s, quad, p, bytes, nbytes)
    IV a
    SV *pair
    SV *s
    SV *quad
    SV *p
    SV *bytes
    UV nbytes
  CODE:
    {
      double pair_buffer[2];
      int32_t quad_buffer[4];
      AV *av;
      SSize_t count, i;
      uint8_t *byte_buffer;
      av = xs_av(aTHX_ pair, "test_array_mixed");
      for(i = 0; i < 2; i++)
        pair_buffer[i] = SvNV(xs_av_elem(aTHX_ av, i));
      av = xs_av(aTHX_ quad, "test_array_mixed");
      for(i = 0; i < 4; i++)
        quad_buffer[i] = (int32_t) SvIV(xs_av_elem(aTHX_ av, i));
      av = xs_av(aTHX_ bytes, "test_array_mixed");
      count = xs_av_count(aTHX_ av, nbytes, "test_array_mixed");
      Newx(byte_buffer, count ? count : 1, uint8_t);
      for(i = 0; i < count; i++)
        byte_buffer[i] = (uint8_t) SvUV(xs_av_elem(aTHX_ av, i));
      RETVAL = test_array_mixed((int32_t) a, pair_buffer, xs_string_or_null(aTHX_ s), quad_buffer,
                                SvOK(p) ? INT2PTR(void *, SvIV(p)) : NULL, byte_buffer, (size_t) nbytes);
      Safefree(byte_buffer);
    }
  OUTPUT:
    RETVAL


MODULE = FFI::Performance::XS   PACKAGE = FFI::Performance::XS::Handle


IV
value(h)
    SV *h
  CODE:
    RETVAL = test_handle_value(xs_sv_to_handle(aTHX_ h));
  OUTPUT:
    RETVAL


IV
value_opaque(p)
    IV p
  CODE:
    RETVAL = test_handle_value(INT2PTR(test_handle_t *, p));
  OUTPUT:
    RETVAL


SV *
first()
  CODE:
    RETVAL = xs_handle_to_sv(aTHX_ test_handle_first());
  OUTPUT:
    RETVAL


IV
first_opaque()
  CODE:
    RETVAL = PTR2IV(test_handle_first());
  OUTPUT:
    RETVAL


SV *
peer(h)
    SV *h
  CODE:
    RETVAL = xs_handle_to_sv(aTHX_ test_handle_peer(xs_sv_to_handle(aTHX_ h)));
  OUTPUT:
    RETVAL


IV
peer_opaque(p)
    IV p
  CODE:
    RETVAL = PTR2IV(test_handle_peer(INT2PTR(test_handle_t *, p)));
  OUTPUT:
    RETVAL


IV
mixed(h, name, n, out)
    SV *h
    const char *name
    IV n
    SV *out
  CODE:
    RETVAL = xs_handle_mixed(aTHX_ xs_sv_to_handle(aTHX_ h), name, n, out);
  OUTPUT:
    RETVAL


IV
mixed_opaque(p, name, n, out)
    IV p
    const char *name
    IV n
    SV *out
  CODE:
    RETVAL = xs_handle_mixed(aTHX_ INT2PTR(test_handle_t *, p), name, n, out);
  OUTPUT:
    RETVAL
