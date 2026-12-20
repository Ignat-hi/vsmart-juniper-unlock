void *__fastcall sub_6CB4(void *result)
{
  _UNKNOWN **v1; // x8

  if ( result != nullptr )
  {
    v1 = &off_E1D0;
    while ( 1 )
    {
      v1 = (_UNKNOWN **)*v1;
      if ( v1 == &off_E1D0 )
        break;
      if ( *(v1 - 3) == result )
      {
        *((_BYTE *)v1 - 4) = 0;
        qword_E320 += (_QWORD)*(v1 - 2) << 12;
        return result;
      }
    }
  }
  return result;
}
