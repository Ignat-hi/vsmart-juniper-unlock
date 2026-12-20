__int64 __fastcall sub_3B0A0(__int64 a1, unsigned int a2)
{
  char ***v2; // x21
  __int64 v4; // x22
  char ***v5; // x23
  char *v6; // x20
  __int64 v7; // x0

  v2 = &(&off_5BE50)[2 * a2];
  if ( *v2 != nullptr )
  {
    v4 = 0;
    v5 = &(&off_5BE50)[2 * a2 + 1];
    while ( v4 < *(int *)v5 )
    {
      v6 = (*v2)[v4];
      v7 = sub_3E694();
      ++v4;
      if ( sub_2A56C(a1, v6, v7) == 0 )
        return 1;
    }
  }
  return 0;
}
