__int64 __fastcall sub_391C(_BYTE *a1)
{
  int v2; // w0

  if ( a1 == nullptr )
    return 80;
  v2 = sub_37F0();
  if ( v2 == -1 )
    return 80;
  *a1 = 0;
  if ( (v2 & 0x47) == 0x40 )
    *a1 = 1;
  return 0;
}
