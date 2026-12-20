__int64 __fastcall sub_3F480(__int64 a1, int a2)
{
  unsigned __int64 v4; // x21
  __int64 v5; // x0
  char v6; // cf
  char v7; // zf

  v4 = sub_2A398(&byte_72794);
  v5 = sub_40578();
  if ( !v7 & v6 )
    v5 = sub_40558(v5);
  if ( v4 > 0x1000 )
    sub_40548(v5);
  return sub_295B4(&byte_72794, 4096 - v4, a1, a2);
}
